import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rf_uangku/logic.dart';
import 'package:rf_uangku/models.dart';
import 'package:rf_uangku/services.dart';
import 'package:rf_uangku/store.dart';
import 'package:rf_uangku/sync.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('format Rupiah dan tanggal konsisten dengan web', () {
    expect(formatRupiah(1234567), 'Rp 1.234.567');
    expect(formatRupiah(-5000), '-Rp 5.000');
    expect(formatCompactRupiah(1_500_000), 'Rp 1,5 jt');
    expect(monthKey(DateTime(2026, 7, 15)), '2026-07');
    final range = monthRange(DateTime(2026, 7, 15));
    expect(range.start, '2026-07-01');
    expect(range.end, '2026-07-31');
  });

  test('hash record stabil terhadap urutan kunci dan field baru', () {
    const a = {'id': 'tx-1', 'amount': 1000, 'note': 'Makan'};
    const b = {'note': 'Makan', 'amount': 1000, 'id': 'tx-1'};
    expect(hashRecord(a), hashRecord(b));
    expect(hashRecord(a), isNot(hashRecord({'id': 'tx-1', 'amount': 2000, 'note': 'Makan'})));
    expect(hashRecord(const {'newField': 'opsional', ...a}),
        isNot(hashRecord(a)));
  });

  test('deteksi notifikasi bank mengabaikan OTP dan saldo', () {
    final base = DateTime(2026, 7, 15).millisecondsSinceEpoch;
    final otp = parseBankNotification(RawBankNotif(
        id: 'n1', pkg: 'com.bca', title: 'BCA', text: 'Kode OTP Anda 123456', time: base));
    expect(otp, isNull);
    final tx = parseBankNotification(RawBankNotif(
        id: 'n2',
        pkg: 'com.bca',
        title: 'BCA',
        text: 'Pembayaran QR Rp 25.000 berhasil. Saldo Rp 1.000.000',
        time: base));
    expect(tx, isNotNull);
    expect(tx!.type, TxType.expense);
    expect(tx.amount, 25000);
    expect(tx.source, 'BCA');
  });

  test('backup terenkripsi kompatibel dengan format WebCrypto AES-GCM', () async {
    final store = MemoryStore();
    final service = BackupService(store);
    const plain = '{"app":"rf-uangku","version":8,"accounts":[]}';
    final envelope = await service.encrypt(plain, 'rahasia123');
    final map = asMap(jsonDecode(envelope));
    expect(map['app'], 'rf-uangku');
    expect(map['encrypted'], true);
    expect(map['cipher'], 'AES-GCM');
    expect(map['kdf'], 'PBKDF2-SHA256');
    expect(base64Decode(str(map, 'salt')).length, 16);
    expect(base64Decode(str(map, 'iv')).length, 12);
    expect(base64Decode(str(map, 'data')).length, plain.length + 16);
    expect(await service.decrypt(envelope, 'rahasia123'), plain);
    await expectLater(service.decrypt(envelope, 'salah1234'),
        throwsA(isA<FormatException>()));
  });

  test('restore backup lama tidak menghapus data lokal', () async {
    final store = MemoryStore();
    await store.put('accounts', <String, dynamic>{
      'id': 'acc-lokal',
      'name': 'Tunai',
      'kind': 'cash',
      'openingBalance': 0,
      'color': '#10b981',
      'sortOrder': 1,
      'archived': false,
      'createdAt': '2026-01-01T00:00:00.000Z',
    });
    await store.notifyChanged();
    final legacy = jsonEncode(<String, dynamic>{
      'app': 'rf-uangku',
      'version': 1,
      'accounts': [
        <String, dynamic>{
          'id': 'acc-lama',
          'name': 'BCA',
          'kind': 'bank',
          'openingBalance': 0,
          'color': '#2563eb',
          'sortOrder': 2,
          'archived': false,
          'createdAt': '2025-01-01T00:00:00.000Z',
        }
      ],
    });
    final count = await BackupService(store).restore(legacy);
    expect(count, 1);
    expect(store.accounts.map((a) => a.id), containsAll(['acc-lokal', 'acc-lama']));
  });

  test('sinkron pertama cloud wins dan field baru tidak dihapus klien lama', () async {
    final local = MemoryStore();
    final remote = MemoryRemote([
      RemoteRow(
        key: 'accounts|acc-1',
        data: <String, dynamic>{
          'id': 'acc-1',
          'name': 'BCA',
          'kind': 'bank',
          'openingBalance': 0,
          'color': '#2563eb',
          'sortOrder': 1,
          'archived': false,
          'newCloudField': 'tidak dikenal klien lama',
          'createdAt': '2026-01-01T00:00:00.000Z',
          'updatedAt': '2026-01-02T00:00:00.000Z',
        },
        deleted: false,
        clientTs: 2000,
        serverTs: '2026-01-02T00:00:00.000001Z',
      ),
    ]);
    await local.put('accounts', <String, dynamic>{
      'id': 'acc-1',
      'name': 'BCA lokal',
      'kind': 'bank',
      'openingBalance': 0,
      'color': '#2563eb',
      'sortOrder': 1,
      'archived': false,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'updatedAt': '2026-01-01T00:00:00.000Z',
    });
    await local.notifyChanged();
    final engine = SyncEngine(local, remote,
        now: () => DateTime.utc(2026, 1, 3));
    final report = await engine.syncOnce();
    expect(report.firstSync, isTrue);
    expect(report.applied, 1);
    expect((await local.get('accounts', 'acc-1'))!['newCloudField'],
        'tidak dikenal klien lama');
    expect(remote.pushed, isEmpty);
  });

  test('tombstone hanya dibuat untuk record yang benar-benar hilang lokal', () async {
    final local = MemoryStore();
    await local.put('categories', <String, dynamic>{
      'id': 'cat-1',
      'name': 'Makan',
      'type': 'expense',
      'color': '#f59e0b',
      'sortOrder': 1,
      'archived': false,
      'createdAt': '2026-01-01T00:00:00.000Z',
    });
    await local.notifyChanged();
    final remote = MemoryRemote();
    final engine = SyncEngine(local, remote,
        now: () => DateTime.utc(2026, 1, 3));
    await engine.syncOnce();
    expect(remote.pushed.length, 1);
    expect(remote.pushed.first.deleted, isFalse);

    await local.setSetting(syncCursorKey, '2026-01-01T00:00:00.000000Z');
    await local.delete('categories', 'cat-1');
    await local.notifyChanged();
    await engine.syncOnce();
    final last = remote.pushed.last;
    expect(last.key, 'categories|cat-1');
    expect(last.deleted, isTrue);
    expect(last.data, isNull);
    expect(remote.pushed.where((r) => r.key == 'categories|cat-cloud'), isEmpty);
  });
}
