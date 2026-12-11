import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Persists the Supabase session in the platform keystore/keychain instead of
/// plain SharedPreferences.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({this.legacySharedPreferencesKey});

  /// Key used by the previous SharedPreferences-backed session storage. It is
  /// removed on first launch so a plaintext refresh token does not stay behind.
  final String? legacySharedPreferencesKey;

  static const _key = 'phonek_supabase_session';
  static const _storage = FlutterSecureStorage();

  String? _cached;

  @override
  Future<void> initialize() async {
    // Prefer an already-migrated secure session. Never overwrite it with a
    // stale plaintext copy left behind by an interrupted cleanup.
    _cached = await _storage.read(key: _key);
    if (_cached != null || legacySharedPreferencesKey == null) return;

    try {
      final preferences = await SharedPreferences.getInstance();
      final legacySession = preferences.getString(legacySharedPreferencesKey!);
      if (legacySession == null || legacySession.isEmpty) return;

      // Remove the old value only after the secure write has succeeded.
      await _storage.write(key: _key, value: legacySession);
      _cached = legacySession;
      await preferences.remove(legacySharedPreferencesKey!);
    } catch (_) {
      // Keep the legacy value if migration fails; do not lock the user out.
    }
  }

  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;

  @override
  Future<String?> accessToken() async {
    final cached = _cached;
    if (cached != null) return cached;
    final stored = await _storage.read(key: _key);
    _cached = stored;
    return stored;
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    _cached = persistSessionString;
    await _storage.write(key: _key, value: persistSessionString);
  }

  @override
  Future<void> removePersistedSession() async {
    _cached = null;
    await _storage.delete(key: _key);
  }
}
