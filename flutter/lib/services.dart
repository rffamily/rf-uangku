import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:image/image.dart' as img;
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:uuid/uuid.dart';

import 'logic.dart';
import 'models.dart';
import 'store.dart';

const String groqUrl = 'https://api.groq.com/openai/v1/chat/completions';
const String groqModelsUrl = 'https://api.groq.com/openai/v1/models';
const int minBackupPasswordLength = 8;

class GroqModelInfo {
  GroqModelInfo({required this.id, this.active = true, this.contextWindow});
  final String id;
  final bool active;
  final int? contextWindow;
}

class GroqError implements Exception {
  const GroqError(this.message);
  final String message;
  @override
  String toString() => message;
}

String _groqErrorMessage(http.Response response) {
  String message = 'Groq error (${response.statusCode})';
  try {
    final body = asMap(jsonDecode(response.body));
    final error = asMap(body['error']);
    if (str(error, 'message').isNotEmpty) message = str(error, 'message');
  } catch (_) {}
  if (response.statusCode == 401) return 'API key Groq tidak valid. Periksa di Pengaturan.';
  if (response.statusCode == 404) {
    return 'Model Groq tidak ditemukan atau sudah tidak aktif. Buka Pengaturan, tekan Cari model aktif, pilih model lain.';
  }
  if (response.statusCode == 429) return 'Kuota Groq sedang penuh. Coba lagi beberapa saat.';
  if (RegExp(r'model.*(not found|does not exist|decommission|not supported|invalid)',
      caseSensitive: false).hasMatch(message)) {
    return 'Model Groq tidak tersedia. Buka Pengaturan, pilih model aktif lain, lalu tes.';
  }
  return message;
}

class GroqService {
  GroqService(this.apiKey, {this.model = defaultGroqModel, this.visionModel = defaultGroqVisionModel});
  final String apiKey;
  final String model;
  final String visionModel;

  Future<http.Response> _post(List<Map<String, dynamic>> messages,
      {required String usedModel, double temperature = 0.2, int maxTokens = 700}) async {
    return http.post(
      Uri.parse(groqUrl),
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(<String, dynamic>{
        'model': usedModel,
        'messages': messages,
        'temperature': temperature,
        'max_tokens': maxTokens,
      }),
    );
  }

  String _reply(http.Response response) {
    if (response.statusCode != 200) throw GroqError(_groqErrorMessage(response));
    final body = asMap(jsonDecode(response.body));
    final choices = body['choices'] is List ? body['choices'] as List : <dynamic>[];
    if (choices.isEmpty) return '';
    return str(asMap(asMap(choices.first)['message']), 'content').trim();
  }

  static Map<String, dynamic>? parseJsonObject(String text) {
    final cleaned = text
        .replaceAll(RegExp(r'^```(?:json)?\s*', multiLine: true), '')
        .replaceAll(RegExp(r'```\s*$'), '')
        .trim();
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    try {
      final decoded = jsonDecode(cleaned.substring(start, end + 1));
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<String> testConnection() async {
    final response = await _post([
      {'role': 'user', 'content': 'Balas tepat satu kata: siap'},
    ], usedModel: model, maxTokens: 16);
    return _reply(response);
  }

  Future<List<GroqModelInfo>> listModels() async {
    final response = await http.get(
      Uri.parse(groqModelsUrl),
      headers: {'Authorization': 'Bearer $apiKey'},
    );
    if (response.statusCode != 200) throw GroqError(_groqErrorMessage(response));
    final body = asMap(jsonDecode(response.body));
    final items = body['data'] is List ? body['data'] as List : <dynamic>[];
    const markers = ['whisper', 'tts', 'guard', 'embed', 'moderation', 'rerank', 'transcribe', 'speech'];
    final models = <GroqModelInfo>[];
    for (final raw in items) {
      final item = asMap(raw);
      final id = str(item, 'id');
      final lower = id.toLowerCase();
      if (id.isEmpty || item['active'] == false) continue;
      if (markers.any(lower.contains)) continue;
      final context = item['context_window'];
      models.add(GroqModelInfo(
          id: id,
          active: true,
          contextWindow: context is num ? context.toInt() : null));
    }
    models.sort((a, b) => a.id.compareTo(b.id));
    return models;
  }

  String _categoryList(TxType type, List<Category> categories) =>
      aiCategoryList(type, categories);

  Future<Map<String, dynamic>?> parseText(String text, List<Category> categories,
      List<Account> accounts, {String? today}) async {
    final day = today ?? todayISO();
    final incomeCats = _categoryList(TxType.income, categories);
    final expenseCats = _categoryList(TxType.expense, categories);
    final accountNames = accounts.where((a) => !a.archived).map((a) => a.name).join(', ');
    final system = 'Kamu adalah parser transaksi keuangan pribadi berbahasa Indonesia. '
        'Hari ini: $day. Kembalikan HANYA objek JSON valid tanpa markdown dengan schema: '
        '{"type":"income"|"expense","amount":number,"categoryName":string,"accountName":string,'
        '"occurredAt":"YYYY-MM-DD","note":string} atau untuk transfer antar rekening: '
        '{"type":"transfer","amount":number,"fee":number,"fromAccountName":string,'
        '"toAccountName":string,"occurredAt":"YYYY-MM-DD","note":string}. '
        'amount angka bulat Rupiah positif. Pindah uang antar rekening sendiri adalah transfer, '
        'bukan pemasukan/pengeluaran. Fee hanya bila disebut.\n'
        'Kategori pemasukan:\n$incomeCats\nKategori pengeluaran:\n$expenseCats\n'
        'Rekening: $accountNames';
    final response = await _post([
      {'role': 'system', 'content': system},
      {'role': 'user', 'content': text},
    ], usedModel: model);
    return parseJsonObject(_reply(response));
  }

  Future<Map<String, dynamic>?> parseReceipt(String dataUrl, List<Category> categories,
      List<Account> accounts) async {
    final expenseCats = _categoryList(TxType.expense, categories);
    final accountNames = accounts.where((a) => !a.archived).map((a) => a.name).join(', ');
    final system = 'Baca struk belanja Indonesia ini. Kembalikan HANYA objek JSON valid tanpa '
        'markdown: {"merchant":string,"amount":number,"occurredAt":"YYYY-MM-DD",'
        '"categoryName":string,"accountName":string,"items":[{"name":string,"amount":number}]}. '
        'Hari ini: ${todayISO()}. amount total angka bulat Rupiah.\n'
        'Kategori pengeluaran:\n$expenseCats\nRekening: $accountNames';
    final response = await _post([
      {'role': 'system', 'content': system},
      {
        'role': 'user',
        'content': [
          {'type': 'text', 'text': 'Ekstrak isi struk ini sebagai JSON.'},
          {
            'type': 'image_url',
            'image_url': {'url': dataUrl},
          },
        ],
      },
    ], usedModel: visionModel, maxTokens: 1200);
    return parseJsonObject(_reply(response));
  }

  Future<String> chat(String prompt, List<Category> categories, List<Account> accounts,
      {List<Transaction>? recent}) async {
    final system = 'Kamu asisten keuangan pribadi RF Uangku. Jawab singkat dalam Bahasa '
        'Indonesia, tanpa emoji. Bila pengguna meminta mencatat transaksi, sertakan JSON '
        'pada baris terakhir: {"type":"income"|"expense"|"transfer","amount":number,'
        '"categoryName":string,"accountName":string,"fromAccountName":string,'
        '"toAccountName":string,"fee":number,"occurredAt":"YYYY-MM-DD","note":string}. '
        'Kategori pemasukan:\n${_categoryList(TxType.income, categories)}\n'
        'Kategori pengeluaran:\n${_categoryList(TxType.expense, categories)}\n'
        'Rekening: ${accounts.where((a) => !a.archived).map((a) => a.name).join(', ')}\n'
        'Hari ini: ${todayISO()}';
    final context = recent == null || recent.isEmpty
        ? ''
        : '\nTransaksi terakhir: ${recent.take(15).map((t) =>
            '${t.occurredAt} ${txTypeStr(t.type)} ${formatRupiah(t.amount)} ${t.note}').join('; ')}';
    final response = await _post([
      {'role': 'system', 'content': system},
      {'role': 'user', 'content': '$prompt$context'},
    ], usedModel: model, temperature: 0.4, maxTokens: 900);
    return _reply(response);
  }
}

class BackupService {
  BackupService(this.store);
  final LocalStore store;

  Future<JsonMap> build() async => <String, dynamic>{
        'app': 'rf-uangku',
        'version': 8,
        'exportedAt': nowIso(),
        'accounts': store.accounts.map((a) => a.toJson()).toList(),
        'categories': store.categories.map((c) => c.toJson()).toList(),
        'transactions': store.transactions.map((t) => t.toJson()).toList(),
        'budgets': store.budgets.map((b) => b.toJson()).toList(),
        'recurringTransactions':
            store.recurringTransactions.map((r) => r.toJson()).toList(),
        'transfers': store.transfers.map((t) => t.toJson()).toList(),
        'goals': store.goals.map((g) => g.toJson()).toList(),
        'goalContributions': store.goalContributions.map((g) => g.toJson()).toList(),
        'debts': store.debts.map((d) => d.toJson()).toList(),
        'debtPayments': store.debtPayments.map((d) => d.toJson()).toList(),
        'favorites': store.favorites.map((f) => f.toJson()).toList(),
        'receipts': store.receipts.map((r) => r.toJson()).toList(),
        'kprSimulations': store.kprSimulations.map((k) => k.toJson()).toList(),
        'profile': <String, dynamic>{
          'name': await store.getSetting('profileName', defaultProfileName),
        },
      };

  /// Menggabungkan backup versi 1 sampai 8 tanpa menghapus data lokal yang tidak ada di berkas.
  Future<int> restore(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Berkas backup bukan objek JSON valid.');
    }
    if (str(decoded, 'app') != 'rf-uangku') {
      throw const FormatException('Berkas bukan backup RF Uangku.');
    }
    const tableMap = <String, String>{
      'accounts': 'accounts',
      'categories': 'categories',
      'transactions': 'transactions',
      'budgets': 'budgets',
      'recurringTransactions': 'recurringTransactions',
      'transfers': 'transfers',
      'goals': 'goals',
      'goalContributions': 'goalContributions',
      'debts': 'debts',
      'debtPayments': 'debtPayments',
      'favorites': 'favorites',
      'receipts': 'receipts',
      'kprSimulations': 'kprSimulations',
    };
    var count = 0;
    for (final entry in tableMap.entries) {
      final list = decoded[entry.key];
      if (list is! List) continue;
      final records = <JsonMap>[];
      for (final raw in list) {
        if (raw is! Map<String, dynamic>) continue;
        final id = str(raw, 'id');
        if (id.isEmpty) continue;
        final record = Map<String, dynamic>.from(raw);
        if (entry.value == 'budgets' && str(record, 'effectiveFrom').isEmpty) {
          record['effectiveFrom'] = budgetLegacyMonth;
        }
        if (record['updatedAt'] == null && record['createdAt'] != null) {
          record['updatedAt'] = record['createdAt'];
        }
        records.add(record);
      }
      if (records.isNotEmpty) {
        await store.bulkPut(entry.value, records);
        count += records.length;
      }
    }
    final profile = decoded['profile'];
    if (profile is Map) {
      final name = str(asMap(profile), 'name');
      if (name.isNotEmpty) await store.setSetting('profileName', name);
      final photo = str(asMap(profile), 'photo');
      if (photo.isNotEmpty) await store.setSetting('profilePhoto', photo);
    }
    await store.setSetting('lastBackupAt', nowIso());
    await store.notifyChanged();
    return count;
  }

  Future<String> encrypt(String plaintext, String password) async {
    if (password.length < minBackupPasswordLength) {
      throw ArgumentError('Password minimal $minBackupPasswordLength karakter.');
    }
    final algorithm = AesGcm.with256bits();
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final secret = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 600_000,
      bits: 256,
    ).deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    final nonce = algorithm.newNonce();
    final secretBox = await algorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: secret,
      nonce: nonce,
    );
    final payload = <int>[...secretBox.cipherText, ...secretBox.mac.bytes];
    return jsonEncode(<String, dynamic>{
      'app': 'rf-uangku',
      'encrypted': true,
      'version': 1,
      'kdf': 'PBKDF2-SHA256',
      'iterations': 600_000,
      'cipher': 'AES-GCM',
      'salt': base64Encode(salt),
      'iv': base64Encode(secretBox.nonce),
      'data': base64Encode(payload),
    });
  }

  Future<String> decrypt(String rawJson, String password) async {
    final map = asMap(jsonDecode(rawJson));
    if (map['encrypted'] != true) return rawJson;
    final algorithm = AesGcm.with256bits();
    final salt = base64Decode(str(map, 'salt'));
    final iterations = intOf(map, 'iterations', 600_000);
    if (salt.length != 16 || iterations < 100_000 || iterations > 2_000_000) {
      throw const FormatException('File backup terenkripsi tidak valid.');
    }
    final secret = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
    final data = base64Decode(str(map, 'data'));
    if (data.length < 16) {
      throw const FormatException('File backup terenkripsi tidak valid.');
    }
    final cipherText = data.sublist(0, data.length - 16);
    final mac = data.sublist(data.length - 16);
    final box = SecretBox(
      cipherText,
      nonce: base64Decode(str(map, 'iv')),
      mac: Mac(mac),
    );
    try {
      final plain = await algorithm.decrypt(box, secretKey: secret);
      return utf8.decode(plain);
    } catch (_) {
      throw const FormatException('Password salah atau file backup rusak.');
    }
  }
}

String toCsv(List<String> headers, List<List<String>> rows) {
  String cell(String value) {
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }
  return [headers.map(cell).join(','), ...rows.map((r) => r.map(cell).join(','))].join('\r\n');
}

String transactionsCsv(List<Transaction> transactions, List<Account> accounts,
    List<Category> categories) {
  final accountNames = {for (final a in accounts) a.id: a.name};
  final categoriesById = {for (final c in categories) c.id: c};
  final rows = sortTransactions(transactions).map((t) {
    final category = categoriesById[t.categoryId];
    return <String>[
      t.occurredAt,
      txTypeStr(t.type),
      t.amount.toStringAsFixed(0),
      accountNames[t.accountId] ?? '',
      category == null ? '' : categoryLabel(category, categories),
      t.note ?? '',
      (t.tags).join(' '),
    ];
  }).toList();
  return toCsv(
      ['Tanggal', 'Jenis', 'Nominal', 'Rekening', 'Kategori', 'Catatan', 'Label'], rows);
}

List<Transaction> parseCsvTransactions(String text, List<Account> accounts,
    List<Category> categories) {
  final lines = const LineSplitter().convert(text).where((l) => l.trim().isNotEmpty).toList();
  if (lines.isEmpty) return [];
  int start = lines.first.toLowerCase().contains('tanggal') ? 1 : 0;
  final parsed = <Transaction>[];
  for (var i = start; i < lines.length; i++) {
    final cols = _splitCsvLine(lines[i]);
    if (cols.length < 3) continue;
    final date = cols[0].trim();
    if (!isIsoDate(date)) continue;
    final rawType = cols[1].trim().toLowerCase();
    final type = rawType.startsWith('in') || rawType == 'masuk'
        ? TxType.income
        : TxType.expense;
    final amount = double.tryParse(cols[2].replaceAll(RegExp(r'[^\d.,]'), '')
        .replaceAll('.', '').replaceAll(',', '.')) ??
        0;
    if (amount <= 0) continue;
    final account = accounts.where((a) => a.name.toLowerCase() == cols[3].trim().toLowerCase()).firstOrNull ??
        accounts.firstOrNull;
    final categoryName = cols.length > 4 ? cols[4].trim() : '';
    final category = categories.where((c) =>
        c.type == type &&
        categoryLabel(c, categories).toLowerCase() == categoryName.toLowerCase()).firstOrNull ??
        findCategoryByAiName(categoryName, type, categories);
    if (account == null || category == null) continue;
    final now = nowIso();
    parsed.add(Transaction(
      id: uuidV4(),
      type: type,
      amount: amount.roundToDouble(),
      accountId: account.id,
      categoryId: category.id,
      occurredAt: date,
      note: cols.length > 5 ? cols[5].trim() : '',
      createdAt: now,
      updatedAt: now,
    ));
  }
  return parsed;
}

List<String> _splitCsvLine(String line) {
  final result = <String>[];
  final buffer = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (char == '"') {
      if (quoted && i + 1 < line.length && line[i + 1] == '"') {
        buffer.write('"');
        i += 1;
      } else {
        quoted = !quoted;
      }
    } else if (char == ',' && !quoted) {
      result.add(buffer.toString());
      buffer.clear();
    } else {
      buffer.write(char);
    }
  }
  result.add(buffer.toString());
  return result;
}

Future<Uint8List> compressReceipt(File file, {int maxDimension = 1200}) async {
  final bytes = await file.readAsBytes();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Gambar struk tidak bisa dibaca.');
  final resized = decoded.width > maxDimension || decoded.height > maxDimension
      ? img.copyResize(decoded, width: decoded.width >= decoded.height ? maxDimension : null,
          height: decoded.height > decoded.width ? maxDimension : null)
      : decoded;
  final encoded = img.encodeJpg(resized, quality: 75);
  return Uint8List.fromList(encoded);
}

String toDataUrl(Uint8List bytes) => 'data:image/jpeg;base64,${base64Encode(bytes)}';

Future<Uint8List> buildReportPdf({
  required String title,
  required String rangeLabel,
  required List<Transaction> transactions,
  required List<Account> accounts,
  required List<Category> categories,
}) async {
  final doc = pw.Document();
  final totals = computeTotals(transactions);
  final sorted = [...transactions]
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt) |
        (a.createdAt.compareTo(b.createdAt) >> 30));
  final accountNames = {for (final a in accounts) a.id: a.name};
  final categoryById = {for (final c in categories) c.id: c};
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (context) => [
        pw.Text('RF Uangku', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text(title, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.Text('Periode: $rangeLabel'),
        pw.SizedBox(height: 12),
        pw.Text('Pemasukan: ${formatRupiah(totals.income)}'),
        pw.Text('Pengeluaran: ${formatRupiah(totals.expense)}'),
        pw.Text('Selisih: ${formatRupiah(totals.net)}'),
        pw.SizedBox(height: 16),
        pw.Table.fromTextArray(
          headers: ['Tanggal', 'Jenis', 'Rekening', 'Kategori', 'Nominal', 'Catatan'],
          data: sorted.map((t) {
            final cat = categoryById[t.categoryId];
            return [
              t.occurredAt,
              t.type == TxType.income ? 'Masuk' : 'Keluar',
              accountNames[t.accountId] ?? '',
              cat == null ? '' : categoryLabel(cat, categories),
              formatRupiah(t.amount),
              t.note ?? '',
            ];
          }).toList(),
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellPadding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
        ),
      ],
    ),
  );
  return doc.save();
}

String uuidV4() => const Uuid().v4();
