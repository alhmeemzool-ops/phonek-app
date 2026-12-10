import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS declares required privacy strings and the OAuth scheme', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();

    expect(plist, contains('NSCameraUsageDescription'));
    expect(plist, contains('NSMicrophoneUsageDescription'));
    expect(plist, contains('NSPhotoLibraryUsageDescription'));
    expect(plist, contains('NSLocationWhenInUseUsageDescription'));
    expect(plist, contains('io.supabase.phonek'));
    expect(plist, isNot(contains('NSAllowsArbitraryLoads')));
  });

  test('Android blocks cleartext and app backups', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    expect(manifest, contains('android:usesCleartextTraffic="false"'));
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('io.supabase.phonek'));
    expect(manifest, isNot(contains('android:debuggable="true"')));
  });

  test('release builds always use the production keystore', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();

    expect(
      gradle,
      contains('signingConfig = signingConfigs.getByName("release")'),
    );
    expect(gradle.toLowerCase(), isNot(contains('test-only')));
  });

  test('Supabase session is persisted in secure storage', () {
    final main = File('lib/main.dart').readAsStringSync();

    expect(main, contains('SecureSessionStorage'));
    expect(main, contains('localStorage:'));
    expect(main, contains('legacySharedPreferencesKey'));
  });

  test('logout revokes the session and forgets the stored refresh token', () {
    final state = File('lib/data/app_state.dart').readAsStringSync();
    final start = state.indexOf('Future<void> logout()');
    final end = state.indexOf('Future<void> _loadProfile', start);
    final logout = state.substring(start, end);

    expect(logout, contains('forgetAccountSession'));
    expect(logout, contains('signOut()'));
    expect(logout, isNot(contains('rememberCurrentAccountSession')));
  });
}
