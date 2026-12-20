import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/updater.dart';

Map<String, dynamic> release({
  String tag = 'v1.2.0+72',
  String body = 'Build number: 72',
  bool draft = false,
  bool prerelease = false,
  String apkUrl =
      'https://github.com/D1spell-tech/weboscope/releases/download/v1.2.0%2B72/app-release.apk',
  String digest =
      'sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
}) {
  return {
    'tag_name': tag,
    'name': 'Weboscope v1.2.0 (Build 72)',
    'body': body,
    'draft': draft,
    'prerelease': prerelease,
    'html_url': 'https://github.com/D1spell-tech/weboscope/releases/tag/$tag',
    'assets': [
      {
        'name': 'app-release.apk',
        'browser_download_url': apkUrl,
        'digest': digest,
        'size': 1024,
      },
      {
        'name': 'app-release.apk.sha256',
        'browser_download_url':
            'https://github.com/D1spell-tech/weboscope/releases/download/$tag/app-release.apk.sha256',
        'digest': 'sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        'size': 82,
      },
    ],
  };
}

void main() {
  group('AppUpdate.fromJson', () {
    test('parses release build number and APK metadata', () {
      final update = AppUpdate.fromJson(release());
      expect(update.tagName, 'v1.2.0+72');
      expect(update.versionName, '1.2.0');
      expect(update.buildNumber, 72);
      expect(update.sizeBytes, 1024);
      expect(
        update.expectedSha256,
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      );
    });

    test('falls back to the build number in the tag', () {
      final json = release(body: 'Automated release');
      final update = AppUpdate.fromJson(json);
      expect(update.buildNumber, 72);
    });

    test('rejects prerelease and draft releases', () {
      expect(
        () => AppUpdate.fromJson(release(prerelease: true)),
        throwsFormatException,
      );
      expect(
        () => AppUpdate.fromJson(release(draft: true)),
        throwsFormatException,
      );
    });

    test('rejects non-GitHub APK download URLs', () {
      expect(
        () => AppUpdate.fromJson(
          release(apkUrl: 'https://example.com/app-release.apk'),
        ),
        throwsFormatException,
      );
    });

    test('rejects missing or malformed SHA-256 digest', () {
      expect(
        () => AppUpdate.fromJson(release(digest: 'not-a-digest')),
        throwsFormatException,
      );
    });

    test('rejects releases without a build number', () {
      expect(
        () => AppUpdate.fromJson(release(tag: 'latest', body: 'No build metadata')),
        throwsFormatException,
      );
    });
  });
}
