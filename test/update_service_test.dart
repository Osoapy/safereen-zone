import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/services/update_service.dart';

void main() {
  test('version code follows the workflow formula', () {
    expect(UpdateService.versionCodeFor('v1.2.3'), 1002003);
    expect(UpdateService.versionCodeFor('0.0.1'), 1);
    expect(UpdateService.versionCodeFor('v1.10.0'), 1010000);
    expect(
      UpdateService.versionCodeFor('v1.10.0')! >
          UpdateService.versionCodeFor('v1.9.999')!,
      isTrue,
    );
    expect(UpdateService.versionCodeFor('v1.2'), isNull);
    expect(UpdateService.versionCodeFor('v1.2.3-beta'), isNull);
    expect(UpdateService.versionCodeFor('v1.1000.0'), isNull);
  });

  test('parseRelease picks the apk asset and skips prereleases', () {
    final release = UpdateService.parseRelease({
      'tag_name': 'v1.4.0',
      'body': '- Novidade',
      'assets': [
        {'name': 'notes.txt', 'browser_download_url': 'x', 'size': 1},
        {
          'name': 'safereen-zone-v1.4.0.apk',
          'browser_download_url': 'https://example.com/app.apk',
          'size': 42,
        },
      ],
    })!;
    expect(release.versionCode, 1004000);
    expect(release.apkUrl, 'https://example.com/app.apk');
    expect(release.apkSize, 42);
    expect(
      UpdateService.parseRelease({'tag_name': 'v1.4.0', 'prerelease': true}),
      isNull,
    );
  });
}
