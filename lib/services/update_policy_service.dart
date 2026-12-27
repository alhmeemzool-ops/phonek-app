import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Controls which update feed this installation is allowed to consume.
///
/// The public update manifest is intentionally left unchanged while the
/// owner-only channel is active. This is important for older installations:
/// they do not know about this policy and continue reading update.json.
class PhoneKUpdatePolicyService {
  PhoneKUpdatePolicyService._();

  static const String publicManifestUrl =
      'https://raw.githubusercontent.com/alhmeemzool-ops/phonek-app/main/update.json';
  static const String ownerManifestUrl = 'phonek-owner-update';

  static Future<String> currentOwnerDeviceId() => _deviceId();

  static Future<Map<String, dynamic>> fetchOwnerUpdateManifest() async {
    final response = await Supabase.instance.client.functions.invoke(
      'phonek-owner-update',
      body: {'deviceId': await _deviceId()},
    );
    if (response.status != 200 || response.data is! Map) {
      throw StateError('Owner update gateway rejected the request (${response.status}).');
    }
    return Map<String, dynamic>.from(response.data as Map);
  }
  static const String _deviceIdKey = 'phonek_update_device_id';

  static Future<String> _deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null && existing.length >= 32) return existing;

    final random = Random.secure();
    final generated = List<String>.generate(
      32,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await prefs.setString(_deviceIdKey, generated);
    return generated;
  }

  static Future<Map<String, dynamic>?> _readPolicy() async {
    final result = await Supabase.instance.client
        .from('app_update_policy')
        .select('mode, owner_user_id, owner_device_id')
        .eq('singleton', true)
        .maybeSingle();
    return result;
  }

  static Future<Map<String, dynamic>?> _readAndBindOwnerPolicy() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    final row = await _readPolicy();
    if (row == null) return null;

    final ownerUserId = row['owner_user_id']?.toString();
    var ownerDeviceId = row['owner_device_id']?.toString();
    if (user == null || user.id != ownerUserId) return row;

    if (ownerDeviceId == null || ownerDeviceId.isEmpty) {
      final isAdmin = await client.rpc('is_admin') == true;
      if (!isAdmin) {
        throw const AuthException(
          'حسابك مسجل، لكن Supabase لا يتعرف عليه كمدير فونك.',
        );
      }

      final currentDeviceId = await _deviceId();
      final claimed = await client
          .from('app_update_policy')
          .update({
            'owner_device_id': currentDeviceId,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('singleton', true)
          .isFilter('owner_device_id', null)
          .select('owner_device_id')
          .maybeSingle();

      if (claimed == null ||
          claimed['owner_device_id']?.toString() != currentDeviceId) {
        throw StateError(
          'لم يقبل الخادم تسجيل هذا الهاتف كجهاز المالك. '
          'تحقق من صلاحيات التحديث وسياسة RLS.',
        );
      }

      return _readPolicy();
    }
    return row;
  }

  /// Returns null when this installation must not receive any update.
  /// Failing closed is intentional: a policy/network error must never leak a
  /// private update to a regular installation.
  static Future<String?> manifestUrlForCurrentInstallation() async {
    try {
      final row = await _readAndBindOwnerPolicy();
      if (row == null) return null;

      final mode = row['mode']?.toString();
      if (mode == 'public') return publicManifestUrl;
      if (mode != 'private') return null;

      final user = Supabase.instance.client.auth.currentUser;
      final ownerUserId = row['owner_user_id']?.toString();
      final ownerDeviceId = row['owner_device_id']?.toString();
      if (user == null || user.id != ownerUserId) return null;
      if (ownerDeviceId == null || ownerDeviceId.isEmpty) return null;
      if (await _deviceId() != ownerDeviceId) return null;
      return ownerManifestUrl;
    } catch (error, stackTrace) {
      debugPrint('PhoneK update policy binding failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  /// Accepts only the one-word commands requested for the admin dashboard.
  /// Authorization is enforced again by Postgres RLS, not only by this UI.
  static Future<String> executeCommand(String command) async {
    final normalized = command.trim().toLowerCase();
    final mode = switch (normalized) {
      'خاص' || 'private' => 'private',
      'عام' || 'public' => 'public',
      _ => null,
    };
    if (mode == null) {
      throw const FormatException('اكتب كلمة واحدة فقط: خاص أو عام.');
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) throw const AuthException('سجّل الدخول بحساب المالك أولاً.');

    final row = await _readAndBindOwnerPolicy();
    if (row == null) throw Exception('إعداد سياسة التحديثات غير موجود على الخادم.');

    final ownerUserId = row['owner_user_id']?.toString();
    final ownerDeviceId = row['owner_device_id']?.toString();
    if (user.id != ownerUserId) {
      throw const AuthException('هذا الأمر متاح لحساب مالك فونك فقط.');
    }
    if (ownerDeviceId == null || ownerDeviceId.isEmpty ||
        await _deviceId() != ownerDeviceId) {
      throw const AuthException('هذا الجهاز ليس جهاز المالك المسجل.');
    }
    if (await client.rpc('is_admin') != true) {
      throw const AuthException('لا تملك صلاحية تغيير سياسة التحديثات.');
    }

    await client
        .from('app_update_policy')
        .update({
          'mode': mode,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('singleton', true);

    return mode == 'private'
        ? 'تم تفعيل وضع خاص: التحديثات التجريبية لهذا الجهاز فقط.'
        : 'تم تفعيل وضع عام: التحديثات متاحة للجميع عند الإصدار العام القادم.';
  }

  static Future<String?> currentMode() async {
    try {
      final row = await _readPolicy();
      return row?['mode']?.toString();
    } catch (_) {
      return null;
    }
  }
}
