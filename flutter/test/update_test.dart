import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:rf_uangku/update.dart';

void main() {
  final apkHash = 'a' * 64;
  final armHash = 'b' * 64;
  final sums = '$apkHash  build/app/outputs/flutter-apk/app-release.apk\n'
      '$armHash  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk\n';

  final releaseJson = jsonEncode([
    {
      'tag_name': 'flutter-v1.4.5-8',
      'body': 'Versi 1.4.5+6\n- Perbaikan PIN',
      'assets': [
        {'name': 'rf-uangku-flutter.apk', 'browser_download_url': 'https://example.com/app.apk'},
        {'name': 'rf-uangku-flutter-arm64.apk', 'browser_download_url': 'https://example.com/arm.apk'},
        {'name': 'SHA256SUMS.txt', 'browser_download_url': 'https://example.com/SHA256SUMS.txt'},
      ],
    },
    {
      'tag_name': 'flutter-v1.4.4-7',
      'body': 'Versi 1.4.4+5',
      'assets': [],
    },
    {
      'tag_name': 'web-v2.0.0',
      'body': 'Rilis web',
      'assets': [],
    },
  ]);

  test('versi rilis Flutter diparse dan dibandingkan dengan benar', () {
    expect(parseReleaseVersion('flutter-v1.4.5-8'), '1.4.5');
    expect(parseReleaseVersion('web-v2.0.0'), isNull);
    expect(isNewerVersion('1.4.5', '1.4.4'), isTrue);
    expect(isNewerVersion('1.4.4', '1.4.4'), isFalse);
    expect(isNewerVersion('1.3.9', '1.4.0'), isFalse);
  });

  test('checksum APK universal dan arm64 dicocokkan dari jalur build', () {
    expect(expectedSha256(sums, 'rf-uangku-flutter.apk'), apkHash);
    expect(expectedSha256(sums, 'rf-uangku-flutter-arm64.apk'), armHash);
    expect(expectedSha256(sums, 'lain.apk'), isNull);
  });

  test('cek pembaruan mengabaikan rilis web dan mengambil rilis Flutter terbaru', () async {
    final client = MockClient((request) async {
      if (request.url.toString().contains('releases?')) {
        return Response(releaseJson, 200);
      }
      if (request.url.toString() == 'https://example.com/SHA256SUMS.txt') {
        return Response(sums, 200);
      }
      return Response('', 404);
    });
    final service = UpdateService(client: client);
    final release = await service.check(currentVersion: '1.4.4');
    expect(release, isNotNull);
    expect(release!.version, '1.4.5');
    expect(release.label, 'Versi 1.4.5');
    expect(release.notes, contains('Versi 1.4.5+6'));
    expect(await service.check(currentVersion: '1.4.5'), isNull);
  });
}
