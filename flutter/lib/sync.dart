import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'logic.dart';
import 'models.dart';
import 'store.dart';

const String nativeAuthRedirect = 'rfuangku://auth';
const String syncCursorKey = 'syncCursor';
const String syncSessionKey = 'syncSession';
const String syncFormatSetting = 'syncFormat';
const int syncFormat = 2;
const String lastSyncSetting = 'syncLastAt';
const int pageSize = 500;
const int pushBatchRows = 50;
const int pushBatchChars = 1_500_000;

class SupabaseConfig {
  const SupabaseConfig({required this.url, required this.anonKey});
  final String url;
  final String anonKey;

  static SupabaseConfig? fromEnvironment() {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (url.isEmpty || key.isEmpty) return null;
    return SupabaseConfig(url: url.replaceAll(RegExp(r'/+$'), ''), anonKey: key);
  }
}

class SyncAuthError implements Exception {
  const SyncAuthError([this.message = 'Sesi login berakhir. Masuk lagi dengan Google.']);
  final String message;
  @override
  String toString() => message;
}

class SyncSession {
  SyncSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.userId,
    required this.email,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresAt;
  final String userId;
  final String email;

  JsonMap toJson() => <String, dynamic>{
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresAt': expiresAt,
        'userId': userId,
        'email': email,
      };

  factory SyncSession.fromJson(JsonMap map) => SyncSession(
        accessToken: str(map, 'accessToken'),
        refreshToken: str(map, 'refreshToken'),
        expiresAt: intOf(map, 'expiresAt'),
        userId: str(map, 'userId'),
        email: str(map, 'email'),
      );
}

class RemoteRow {
  RemoteRow({
    required this.key,
    required this.data,
    required this.deleted,
    required this.clientTs,
    required this.serverTs,
  });

  final String key;
  final dynamic data;
  final bool deleted;
  final int clientTs;
  final String serverTs;
}

class PushRow {
  PushRow({
    required this.key,
    required this.data,
    required this.deleted,
    required this.clientTs,
  });

  final String key;
  final dynamic data;
  final bool deleted;
  final int clientTs;
}

abstract class SyncRemote {
  Future<List<RemoteRow>> pull(String? since);
  Future<void> push(List<PushRow> rows);
}

class MemoryRemote implements SyncRemote {
  final List<RemoteRow> rows;
  MemoryRemote([List<RemoteRow>? rows]) : rows = rows ?? <RemoteRow>[];
  final List<PushRow> pushed = <PushRow>[];

  @override
  Future<List<RemoteRow>> pull(String? since) async {
    final result = rows.where((r) =>
        since == null || since.isEmpty || r.serverTs.compareTo(since) >= 0).toList();
    result.sort((a, b) =>
        a.serverTs.compareTo(b.serverTs) | (a.key.compareTo(b.key) >> 30));
    return result;
  }

  @override
  Future<void> push(List<PushRow> incoming) async {
    pushed.addAll(incoming);
    for (final row in incoming) {
      rows.removeWhere((r) => r.key == row.key);
      rows.add(RemoteRow(
          key: row.key,
          data: row.data,
          deleted: row.deleted,
          clientTs: row.clientTs,
          serverTs: DateTime.now().toUtc().microsecondsSinceEpoch.toString().padLeft(20, '0')));
    }
  }
}

String recordKey(String table, String id) => '$table|$id';

({String table, String id})? parseRecordKey(String key) {
  final index = key.indexOf('|');
  if (index <= 0) return null;
  final table = key.substring(0, index);
  final id = key.substring(index + 1);
  if (id.isEmpty || !syncTableNames.contains(table)) return null;
  return (table: table, id: id);
}

class SupabaseRemote implements SyncRemote {
  SupabaseRemote(this.config, this.getToken);
  final SupabaseConfig config;
  final Future<String> Function() getToken;

  Future<http.Response> _rest(String path,
      {String method = 'GET', Map<String, String>? headers, Object? body}) async {
    final token = await getToken();
    final request = http.Request(method, Uri.parse('${config.url}/rest/v1/$path'));
    request.headers.addAll({
      'apikey': config.anonKey,
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      ...?headers,
    });
    if (body != null) request.body = jsonEncode(body);
    final response = await http.Response.fromStream(await request.send());
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SyncAuthError();
    }
    if (response.statusCode >= 400) {
      throw Exception('Server sinkronisasi error (${response.statusCode}).');
    }
    return response;
  }

  @override
  Future<List<RemoteRow>> pull(String? since) async {
    final rows = <RemoteRow>[];
    for (var offset = 0; ; offset += pageSize) {
      final filter = since != null && since.isNotEmpty
          ? '&server_ts=gte.${Uri.encodeComponent(since)}'
          : '';
      final response = await _rest(
          'sync_records?select=record_key,data,deleted,client_ts,server_ts$filter'
          '&order=server_ts.asc,record_key.asc&limit=$pageSize&offset=$offset');
      final page = jsonDecode(response.body) as List<dynamic>;
      for (final raw in page) {
        final item = asMap(raw);
        rows.add(RemoteRow(
          key: str(item, 'record_key'),
          data: item['data'],
          deleted: boolOf(item, 'deleted'),
          clientTs: intOf(item, 'client_ts'),
          serverTs: str(item, 'server_ts'),
        ));
      }
      if (page.length < pageSize) return rows;
    }
  }

  @override
  Future<void> push(List<PushRow> rows) async {
    if (rows.isEmpty) return;
    await _rest('sync_records?on_conflict=user_id,record_key',
        method: 'POST',
        headers: {'Prefer': 'resolution=merge-duplicates,return=minimal'},
        body: rows
            .map((row) => <String, dynamic>{
                  'record_key': row.key,
                  'data': row.data,
                  'deleted': row.deleted,
                  'client_ts': row.clientTs,
                })
            .toList());
  }

  Future<void> saveReminderSettings(
      {required bool enabled, required String remindTime, required String timezone}) async {
    await _rest('reminder_settings?on_conflict=user_id',
        method: 'POST',
        headers: {'Prefer': 'resolution=merge-duplicates,return=minimal'},
        body: <String, dynamic>{
          'enabled': enabled,
          'remind_time': remindTime,
          'timezone': timezone,
          'updated_at': nowIso(),
        });
  }

  Future<void> deleteAll() async {
    await _rest('sync_records?record_key=not.is.null',
        method: 'DELETE', headers: {'Prefer': 'return=minimal'});
  }
}

/// Mengubah galat jaringan mentah menjadi pesan yang bisa ditindaklanjuti pengguna.
String friendlyNetworkError(Object error, {String? host}) {
  final text = error.toString();
  final dns = error is SocketException ||
      text.contains('SocketException') ||
      text.contains('Failed host lookup') ||
      text.contains('No address associated with hostname');
  if (dns) {
    final target = host ?? (error is SocketException ? error.address?.host : null);
    final where = target != null && target.isNotEmpty ? ' ($target)' : '';
    return 'Tidak dapat terhubung ke server RF Uangku$where. Periksa koneksi internet, '
        'matikan Private DNS sementara jika aktif, lalu coba lagi.';
  }
  if (error is TimeoutException || text.contains('TimeoutException')) {
    return 'Koneksi ke server RF Uangku terlalu lama. Periksa jaringan lalu coba lagi.';
  }
  if (error is HandshakeException || text.contains('HandshakeException')) {
    return 'Sambungan aman ke server RF Uangku gagal. Periksa tanggal perangkat dan jaringan.';
  }
  return 'Gangguan jaringan saat menghubungi server RF Uangku. Coba lagi.';
}

class SupabaseAuth {
  SupabaseAuth(this.config, this.store);
  final SupabaseConfig config;
  final LocalStore store;

  Future<void> startGoogleLogin() async {
    final url = Uri.parse(
        '${config.url}/auth/v1/authorize?provider=google&redirect_to='
        '${Uri.encodeComponent(nativeAuthRedirect)}');
    try {
      final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!opened) {
        throw Exception('Tidak bisa membuka browser untuk login Google.');
      }
    } on PlatformException catch (_) {
      throw Exception('Tidak bisa membuka browser untuk login Google. Periksa aplikasi browser default.');
    }
  }

  Future<SyncSession?> loadSession() async {
    final raw = await store.getSetting(syncSessionKey, null);
    if (raw is String && raw.isNotEmpty) {
      return SyncSession.fromJson(decodeJson(raw));
    }
    if (raw is Map) return SyncSession.fromJson(asMap(raw));
    return null;
  }

  Future<void> saveSession(SyncSession session) =>
      store.setSetting(syncSessionKey, jsonEncode(session.toJson()));

  Future<void> signOut() async {
    final session = await loadSession();
    if (session != null) {
      try {
        await http.post(
          Uri.parse('${config.url}/auth/v1/logout'),
          headers: {
            'apikey': config.anonKey,
            'Authorization': 'Bearer ${session.accessToken}',
          },
        );
      } catch (_) {}
    }
    await store.deleteSetting(syncSessionKey);
  }

  /// Menyimpan sesi dari deep link `rfuangku://auth#access_token=...`.
  /// Mengembalikan pesan galat bila ada, null bila berhasil atau bukan tautan auth.
  Future<String?> consumeAuthUrl(String url) async {
    if (!url.startsWith(nativeAuthRedirect)) return null;
    final hashIndex = url.indexOf('#');
    final queryIndex = url.indexOf('?');
    final payload = hashIndex >= 0
        ? url.substring(hashIndex + 1)
        : queryIndex >= 0
            ? url.substring(queryIndex + 1)
            : '';
    final params = Uri.splitQueryString(payload);
    final errorText = params['error_description'] ?? params['error'];
    if (errorText != null && errorText.isNotEmpty) {
      return Uri.decodeComponent(errorText.replaceAll('+', ' '));
    }
    final access = params['access_token'];
    final refresh = params['refresh_token'];
    if (access == null || refresh == null) {
      final code = params['code'];
      if (code != null && code.isNotEmpty) {
        return 'Login Google mengembalikan kode otorisasi, bukan token sesi. Periksa pengaturan Supabase untuk alur implicit pada aplikasi mobile.';
      }
      return 'Login Google tidak mengembalikan token. Coba lagi dan pastikan browser menyelesaikan proses masuk.';
    }
    final userUrl = Uri.parse('${config.url}/auth/v1/user');
    http.Response response;
    try {
      response = await http.get(
        userUrl,
        headers: {'apikey': config.anonKey, 'Authorization': 'Bearer $access'},
      );
    } catch (e) {
      return friendlyNetworkError(e, host: userUrl.host);
    }
    if (response.statusCode != 200) {
      String reason = '';
      try {
        final body = asMap(jsonDecode(response.body));
        reason = str(body, 'msg').isNotEmpty
            ? str(body, 'msg')
            : str(body, 'message').isNotEmpty
                ? str(body, 'message')
                : str(body, 'error_description');
      } catch (_) {}
      return reason.isNotEmpty
          ? 'Login Google gagal diverifikasi: $reason'
          : 'Login Google gagal diverifikasi (HTTP ${response.statusCode}). Coba lagi.';
    }
    final user = asMap(jsonDecode(response.body));
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final expiresIn = int.tryParse(params['expires_in'] ?? '') ?? 3600;
    await saveSession(SyncSession(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: int.tryParse(params['expires_at'] ?? '') ?? (now + expiresIn),
      userId: str(user, 'id'),
      email: str(user, 'email'),
    ));
    return null;
  }

  Future<String> getAccessToken() async {
    final session = await loadSession();
    if (session == null) throw const SyncAuthError('Belum masuk. Masuk dengan Google dulu.');
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (session.expiresAt - 60 > now) return session.accessToken;
    final response = await http.post(
      Uri.parse('${config.url}/auth/v1/token?grant_type=refresh_token'),
      headers: {'apikey': config.anonKey, 'Content-Type': 'application/json'},
      body: jsonEncode(<String, dynamic>{'refresh_token': session.refreshToken}),
    );
    if (response.statusCode != 200) {
      await store.deleteSetting(syncSessionKey);
      throw const SyncAuthError();
    }
    final token = asMap(jsonDecode(response.body));
    final next = SyncSession(
      accessToken: str(token, 'access_token'),
      refreshToken: str(token, 'refresh_token', session.refreshToken),
      expiresAt: intOf(token, 'expires_at', now + (intOf(token, 'expires_in', 3600))),
      userId: session.userId,
      email: session.email,
    );
    await saveSession(next);
    return next.accessToken;
  }
}

class SyncReport {
  SyncReport({this.pulled = 0, this.applied = 0, this.pushed = 0, this.firstSync = false});
  int pulled;
  int applied;
  int pushed;
  bool firstSync;
}

/// Mesin sinkron dua arah yang kompatibel dengan web dan APK Capacitor.
///
/// Kompatibilitas mundur: data disimpan apa adanya di kolom `jsonb`, field baru selalu
/// opsional, tombstone hanya dibuat dari record yang benar-benar hilang di lokal, dan
/// konflik diselesaikan dengan `client_ts` monoton serta aturan `sync_records_guard` di server.
/// Klien lama yang mengirim JSON tanpa field baru tidak menghapus data baru karena tidak
/// pernah mengirim tombstone untuk record yang tidak pernah dikenalnya.
class SyncEngine {
  SyncEngine(this.store, this.remote, {DateTime Function()? now})
      : now = now ?? DateTime.now;
  final LocalStore store;
  final SyncRemote remote;
  final DateTime Function() now;

  Future<Map<String, SyncStateRow>> _loadState() async => {
        for (final row in await store.all('syncState'))
          row['id'] as String: SyncStateRow.fromJson(row),
      };

  Future<int> markLocalChanges() async {
    final state = await _loadState();
    final changed = await _scanLocal(state);
    if (changed.isNotEmpty) {
      await store.bulkPut('syncState', changed.map((r) => r.toJson()).toList());
    }
    return changed.length;
  }

  Future<List<SyncStateRow>> _scanLocal(Map<String, SyncStateRow> state) async {
    final changed = <SyncStateRow>[];
    int timestamp(SyncStateRow? previous) =>
        [now().millisecondsSinceEpoch, (previous?.ts ?? 0) + 1].reduce((a, b) => a > b ? a : b);
    for (final table in syncTableNames) {
      final records = await store.all(table);
      final seen = <String>{};
      for (final record in records) {
        final id = str(record, 'id');
        if (id.isEmpty) continue;
        final key = recordKey(table, id);
        seen.add(key);
        final hash = hashRecord(record);
        final existing = state[key];
        if (existing == null || existing.deleted || existing.hash != hash) {
          final row = SyncStateRow(
              key: key, hash: hash, ts: timestamp(existing), pushed: false, deleted: false);
          state[key] = row;
          changed.add(row);
        }
      }
      final prefix = '$table|';
      for (final entry in state.entries.toList()) {
        if (!entry.key.startsWith(prefix) || entry.value.deleted || seen.contains(entry.key)) {
          continue;
        }
        final row = SyncStateRow(
            key: entry.key, hash: '', ts: timestamp(entry.value), pushed: false, deleted: true);
        state[entry.key] = row;
        changed.add(row);
      }
    }
    return changed;
  }

  Future<SyncReport> syncOnce() async {
    final storedCursor = await store.getSetting(syncCursorKey, null);
    final cursor = storedCursor is String && storedCursor.isNotEmpty ? storedCursor : null;
    final firstSync = cursor == null;
    final state = await _loadState();
    final report = SyncReport(firstSync: firstSync);
    String? nextCursor = cursor;

    Future<void> pull(bool remoteWins) async {
      final rows = await remote.pull(cursor);
      report.pulled += rows.length;
      for (final row in rows) {
        final currentCursor = nextCursor;
        if (currentCursor == null || row.serverTs.compareTo(currentCursor) > 0) {
          nextCursor = row.serverTs;
        }
        final parsed = parseRecordKey(row.key);
        if (parsed == null) continue;
        final existing = state[row.key];
        if (!remoteWins && existing != null) {
          if (existing.pushed && existing.ts == row.clientTs) continue;
          if (existing.ts > row.clientTs) continue;
        }
        JsonMap? record;
        if (!row.deleted && row.data is Map) {
          final candidate = asMap(row.data);
          if (str(candidate, 'id') == parsed.id) record = candidate;
        }
        final SyncStateRow next;
        if (record != null) {
          await store.put(parsed.table, record);
          final stored = await store.get(parsed.table, parsed.id);
          next = SyncStateRow(
              key: row.key,
              hash: hashRecord(stored ?? record),
              ts: row.clientTs,
              pushed: true,
              deleted: false);
        } else {
          await store.delete(parsed.table, parsed.id);
          next = SyncStateRow(
              key: row.key, hash: '', ts: row.clientTs, pushed: true, deleted: true);
        }
        await store.put('syncState', next.toJson());
        state[row.key] = next;
        report.applied += 1;
      }
    }

    if (firstSync) await pull(true);
    final changed = await _scanLocal(state);
    if (changed.isNotEmpty) {
      await store.bulkPut('syncState', changed.map((r) => r.toJson()).toList());
    }
    if (!firstSync) await pull(false);

    final pending = state.values.where((row) => !row.pushed).toList();
    var batch = <PushRow>[];
    var batchStates = <SyncStateRow>[];
    var batchChars = 0;
    Future<void> flush() async {
      if (batch.isEmpty) return;
      await remote.push(batch);
      final done = batchStates
          .map((row) => SyncStateRow(
              key: row.key,
              hash: row.hash,
              ts: row.ts,
              pushed: true,
              deleted: row.deleted))
          .toList();
      await store.bulkPut('syncState', done.map((r) => r.toJson()).toList());
      for (final row in done) {
        state[row.key] = row;
      }
      report.pushed += done.length;
      batch = <PushRow>[];
      batchStates = <SyncStateRow>[];
      batchChars = 0;
    }

    for (final row in pending) {
      final parsed = parseRecordKey(row.key);
      if (parsed == null) continue;
      final pushRow = row.deleted
          ? PushRow(key: row.key, data: null, deleted: true, clientTs: row.ts)
          : PushRow(
              key: row.key,
              data: await store.get(parsed.table, parsed.id),
              deleted: false,
              clientTs: row.ts);
      if (pushRow.data == null && !pushRow.deleted) continue;
      final size = (pushRow.data == null ? 0 : jsonEncode(pushRow.data).length) + 200;
      if (batch.length >= pushBatchRows || (batch.isNotEmpty && batchChars + size > pushBatchChars)) {
        await flush();
      }
      batch.add(pushRow);
      batchStates.add(row);
      batchChars += size;
    }
    await flush();
    await store.setSetting(syncCursorKey, nextCursor ?? '');
    return report;
  }

  Future<void> resetLocalState() async {
    await store.clear('syncState');
    await store.deleteSetting(syncCursorKey);
  }
}

