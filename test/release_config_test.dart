import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Android release configuration', () {
    test('uses the app id and requires real release signing', () {
      final String gradle =
          File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('namespace = "com.atomfit.app"'));
      expect(gradle, contains('applicationId = "com.atomfit.app"'));
      expect(gradle, isNot(contains('com.example.atomfit')));
      expect(gradle, isNot(contains('signingConfigs.getByName("debug")')));
      expect(gradle, contains('ANDROID_KEYSTORE_PATH'));
      expect(gradle, contains('key.properties.example'));
    });

    test('Dart rest-auto-open channel matches MainActivity', () {
      final String dart =
          File('lib/services/rest_auto_open.dart').readAsStringSync();
      final String kotlin = File(
        'android/app/src/main/kotlin/com/atomfit/app/MainActivity.kt',
      ).readAsStringSync();
      expect(dart, contains("MethodChannel('com.atomfit.app/rest_auto_open')"));
      expect(
        kotlin,
        contains('const val CHANNEL = "com.atomfit.app/rest_auto_open"'),
      );
    });

    test('release workflow fails instead of falling back to debug', () {
      final String workflow =
          File('.github/workflows/android_release.yml').readAsStringSync();
      expect(workflow, isNot(contains('--debug')));
      expect(workflow, isNot(contains('|| echo')));
      expect(workflow, contains('flutter build apk --release'));
      expect(workflow, contains('flutter build appbundle --release'));
      expect(workflow, contains('ANDROID_KEYSTORE_BASE64'));
      expect(workflow, contains('if-no-files-found: error'));
    });

    test('release keystore files stay git-ignored', () {
      final String gitignore = File('android/.gitignore').readAsStringSync();
      expect(gitignore, contains('key.properties'));
      expect(gitignore, contains('*.keystore'));
      expect(gitignore, contains('*.jks'));
      expect(File('android/key.properties.example').existsSync(), isTrue);
    });
  });
}
