import 'package:domino_counter/app_update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppUpdateService.normalizeVersion', () {
    test('strips v prefix, build metadata, and prerelease suffix', () {
      expect(AppUpdateService.normalizeVersion('v1.2.1'), '1.2.1');
      expect(AppUpdateService.normalizeVersion('V2.0.0'), '2.0.0');
      expect(AppUpdateService.normalizeVersion('1.2.1-debug'), '1.2.1');
      expect(AppUpdateService.normalizeVersion('1.2.1+4'), '1.2.1');
      expect(AppUpdateService.normalizeVersion(' v0.2.0-beta+5 '), '0.2.0');
    });
  });

  group('AppUpdateService.isNewerVersion', () {
    test('compares semver segments numerically', () {
      expect(AppUpdateService.isNewerVersion('0.1.2', '0.1.3'), isTrue);
      expect(AppUpdateService.isNewerVersion('0.1.2', '0.2.0'), isTrue);
      expect(AppUpdateService.isNewerVersion('0.9.0', '1.0.0'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.9.0', '1.10.0'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.2.0', '1.2.0'), isFalse);
      expect(AppUpdateService.isNewerVersion('1.2.1', '1.2.0'), isFalse);
      expect(AppUpdateService.isNewerVersion('1.2.1-debug', '1.2.2'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.2.1-debug', '1.2.1'), isFalse);
    });
  });

  group('AppUpdateService.selectApkAsset', () {
    const prefix = AppUpdateService.allowedDownloadPrefix;

    test('prefers first matching supported ABI in order', () {
      final assets = [
        {
          'name': 'app-armeabi-v7a-release.apk',
          'browser_download_url': '${prefix}v0.2.0/app-armeabi-v7a-release.apk',
        },
        {
          'name': 'app-arm64-v8a-release.apk',
          'browser_download_url': '${prefix}v0.2.0/app-arm64-v8a-release.apk',
        },
      ];
      final chosen = AppUpdateService.selectApkAsset(
        assets,
        ['arm64-v8a', 'armeabi-v7a'],
      );
      expect(chosen?['name'], 'app-arm64-v8a-release.apk');
    });

    test('falls back to universal APK when no ABI matches', () {
      final assets = [
        {
          'name': 'app-release.apk',
          'browser_download_url': '${prefix}v0.2.0/app-release.apk',
        },
      ];
      final chosen = AppUpdateService.selectApkAsset(assets, ['arm64-v8a']);
      expect(chosen?['name'], 'app-release.apk');
    });

    test('rejects untrusted download URLs and non-APK assets', () {
      final assets = [
        {
          'name': 'app-arm64-v8a-release.apk',
          'browser_download_url': 'https://evil.example.com/app.apk',
        },
        {
          'name': 'checksums.txt',
          'browser_download_url': '${prefix}v0.2.0/checksums.txt',
        },
      ];
      expect(AppUpdateService.selectApkAsset(assets, ['arm64-v8a']), isNull);
    });
  });
}
