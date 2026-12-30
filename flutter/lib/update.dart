import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'sync.dart';

const String updateChannelName = 'app.rf_uangku/update';
const String _repo = 'rffamily/rf-uangku';
const String _releasesApi = 'https://api.github.com/repos/$_repo/releases?per_page=30';

class AppRelease {
  const AppRelease({
    required this.tag,
    required this.version,
    required this.notes,
    required this.assets,
    required this.sha256Sums,
  });

  final String tag;
  final String version;
  final String notes;
  final Map<String, String> assets;
  final String sha256Sums;

  String get label => 'Versi $version';

  String apkAssetName(String abi) => abi == 'arm64-v8a'
      ? 'rf-uangku-flutter-arm64.apk'
      : 'rf-uangku-flutter.apk';
}

String? parseReleaseVersion(String tag) {
  final match = RegExp(r'^flutter-v(\d+\.\d+\.\d+)(?:-\d+)?$').firstMatch(tag);
  return match?.group(1);
}

bool isNewerVersion(String candidate, String current) {
  final a = _versionParts(candidate);
  final b = _versionParts(current);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

List<int>? _versionParts(String version) {
  final parts = version.split('.');
  if (parts.length != 3) return null;
  final nums = parts.map(int.tryParse).toList();
  if (nums.any((n) => n == null)) return null;
  return nums.cast<int>();
}

/// Mencocokkan hash SHA-256 dari SHA256SUMS.txt dengan nama aset APK rilis.
/// Berkas CI memakai jalur build, jadi pencocokan dilakukan pada akhir jalur.
String? expectedSha256(String sums, String assetName) {
  final suffix = switch (assetName) {
    'rf-uangku-flutter-arm64.apk' => 'app-arm64-v8a-release.apk',
    'rf-uangku-flutter.apk' => 'app-release.apk',
    _ => null,
  };
  for (final line in const LineSplitter().convert(sums)) {
    final match = RegExp(r'^([a-fA-F0-9]{64})\s+(.+)$').firstMatch(line.trim());
    if (match == null) continue;
    final path = match.group(2)!.trim();
    if (path == assetName ||
        (suffix != null && (path.endsWith('/$suffix') || path == suffix))) {
      return match.group(1)!.toLowerCase();
    }
  }
  return null;
}

class UpdateService {
  const UpdateService({http.Client? client, MethodChannel? channel})
      : _client = client,
        _channel = channel ?? const MethodChannel(updateChannelName);

  final http.Client? _client;
  final MethodChannel _channel;

  Future<String> deviceAbi() async {
    try {
      final abi = await _channel.invokeMethod<String>('getAbi');
      return abi == null || abi.isEmpty ? 'universal' : abi;
    } on PlatformException catch (_) {
      return 'universal';
    }
  }

  Future<AppRelease?> check({required String currentVersion}) async {
    final own = _client ?? http.Client();
    try {
      final response = await own
          .get(Uri.parse(_releasesApi), headers: const {
            'Accept': 'application/vnd.github+json',
          })
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception('Daftar rilis tidak dapat dibaca (HTTP ${response.statusCode}).');
      }
      final list = jsonDecode(response.body);
      if (list is! List) throw Exception('Daftar rilis tidak valid.');
      final candidates = <AppRelease>[];
      for (final item in list) {
        if (item is! Map) continue;
        final map = asMap(item);
        final tag = str(map, 'tag_name');
        final version = parseReleaseVersion(tag);
        if (version == null) continue;
        final assets = <String, String>{};
        final rawAssets = map['assets'];
        if (rawAssets is List) {
          for (final asset in rawAssets) {
            if (asset is Map) {
              final entry = asMap(asset);
              final name = str(entry, 'name');
              final url = str(entry, 'browser_download_url');
              if (name.isNotEmpty && url.isNotEmpty) assets[name] = url;
            }
          }
        }
        candidates.add(AppRelease(
          tag: tag,
          version: version,
          notes: str(map, 'body'),
          assets: assets,
          sha256Sums: '',
        ));
      }
      if (candidates.isEmpty) return null;
      candidates.sort((a, b) {
        final pa = _versionParts(a.version)!;
        final pb = _versionParts(b.version)!;
        for (var i = 0; i < 3; i++) {
          if (pa[i] != pb[i]) return pb[i].compareTo(pa[i]);
        }
        return 0;
      });
      final latest = candidates.first;
      if (!isNewerVersion(latest.version, currentVersion)) return null;
      final sumsUrl = latest.assets['SHA256SUMS.txt'];
      if (sumsUrl == null) return null;
      final sumsResponse = await own.get(Uri.parse(sumsUrl))
          .timeout(const Duration(seconds: 15));
      if (sumsResponse.statusCode != 200) return null;
      return AppRelease(
        tag: latest.tag,
        version: latest.version,
        notes: latest.notes,
        assets: latest.assets,
        sha256Sums: sumsResponse.body,
      );
    } catch (e) {
      throw Exception(friendlyNetworkError(e, host: 'api.github.com'));
    } finally {
      if (_client == null) own.close();
    }
  }

  Future<String> downloadAndVerify(
    AppRelease release, {
    void Function(int received, int total)? onProgress,
  }) async {
    final assetName = release.apkAssetName(await deviceAbi());
    final expected = expectedSha256(release.sha256Sums, assetName);
    if (expected == null) {
      throw Exception('Checksum untuk $assetName tidak ditemukan di rilis.');
    }
    final url = release.assets[assetName];
    if (url == null) {
      throw Exception('Berkas APK $assetName tidak ditemukan di rilis.');
    }
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/rf-uangku-update.apk');
    if (file.existsSync()) file.deleteSync();
    final own = _client ?? http.Client();
    final sink = file.openWrite();
    var closed = false;
    var received = 0;
    Future<void> closeSink() async {
      if (closed) return;
      closed = true;
      await sink.close();
    }

    try {
      final request = http.Request('GET', Uri.parse(url));
      final response = await own.send(request).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception('Unduhan APK gagal (HTTP ${response.statusCode}).');
      }
      final total = response.contentLength ?? 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await closeSink();
      final digest = sha256.convert(await file.readAsBytes()).toString();
      if (digest != expected) {
        file.deleteSync();
        throw Exception('Checksum APK tidak cocok. Unduhan dibatalkan demi keamanan.');
      }
      return file.path;
    } catch (e) {
      await closeSink();
      if (file.existsSync()) file.deleteSync();
      if (e is Exception && e.toString().contains('Checksum')) rethrow;
      throw Exception(friendlyNetworkError(e, host: Uri.tryParse(url)?.host));
    } finally {
      if (_client == null) own.close();
    }
  }

  Future<void> install(String path) async {
    try {
      await _channel.invokeMethod<bool>('installApk', {'path': path});
    } on PlatformException catch (e) {
      if (e.code == 'INSTALL_PERMISSION') {
        throw Exception('Izinkan pemasangan aplikasi untuk RF Uangku di Pengaturan perangkat, lalu tekan Pasang lagi.');
      }
      throw Exception('Pemasangan pembaruan gagal: ${e.message ?? e.code}.');
    }
  }
}
