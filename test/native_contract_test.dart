import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'CRITICAL release Android has network and foreground audio permissions',
    () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      for (final permission in [
        'android.permission.INTERNET',
        'android.permission.FOREGROUND_SERVICE',
        'android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK',
        'android.permission.WAKE_LOCK',
      ]) {
        expect(manifest, contains('android:name="$permission"'));
      }
      expect(
        manifest,
        contains('android:foregroundServiceType="mediaPlayback"'),
      );
      expect(
        manifest,
        contains('com.ryanheise.audioservice.MediaButtonReceiver'),
      );
    },
  );

  test(
    'MEDIUM iOS declares background audio and supported native UI languages',
    () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('<string>audio</string>'));
      expect(plist, contains('<key>CFBundleLocalizations</key>'));
      for (final language in [
        'en',
        'es',
        'es-MX',
        'pt-BR',
        'fr',
        'de',
        'it',
        'tr',
        'ko',
        'zh-Hans',
        'ja',
        'ru',
      ]) {
        expect(plist, contains('<string>$language</string>'));
      }
    },
  );
}
