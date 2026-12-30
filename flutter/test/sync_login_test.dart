import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rf_uangku/app_state.dart';
import 'package:rf_uangku/models.dart';
import 'package:rf_uangku/store.dart';
import 'package:rf_uangku/sync.dart';

const _config = SupabaseConfig(url: 'https://example.supabase.co', anonKey: 'anon');

Future<AppState> _makeState({MemoryRemote? remote}) async {
  final state = AppState(MemoryStore(), config: _config, remote: remote);
  await state.init();
  await state.auth!.saveSession(SyncSession(
    accessToken: 'token',
    refreshToken: 'refresh',
    expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
    userId: 'user-1',
    email: 'uji@example.com',
  ));
  return state;
}

Transaction _tx(String id) => Transaction(
      id: id,
      type: TxType.expense,
      amount: 10000,
      accountId: 'acc-tunai',
      categoryId: 'cat-exp-1',
      occurredAt: '2026-12-30',
      createdAt: '2026-12-30T00:00:00Z',
      updatedAt: '2026-12-30T00:00:00Z',
    );

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('rekening dan kategori bawaan dianggap data lokal kosong', () async {
    final state = await _makeState();
    expect(await state.hasLocalUserData(), isFalse);
  });

  test('transaksi lokal membuat data dianggap tidak kosong', () async {
    final state = await _makeState();
    await state.store.put('transactions', _tx('tx-1').toJson());
    expect(await state.hasLocalUserData(), isTrue);
  });

  test('rekening bawaan yang diubah membuat data dianggap tidak kosong', () async {
    final state = await _makeState();
    final tunai = await state.store.get('accounts', 'acc-tunai');
    await state.store.put('accounts', {...tunai!, 'name': 'Tunai Saya'});
    expect(await state.hasLocalUserData(), isTrue);
  });

  test('login dengan data lokal kosong langsung menyinkronkan', () async {
    final remote = MemoryRemote();
    final state = await _makeState(remote: remote);
    final error = await state.handleAuthLink('https://example.com/bukan-auth');
    expect(error, isNull);
    expect(state.syncConfirmPending.value, isFalse);
    expect(remote.pushed, isNotEmpty);
    expect(await state.store.getSetting(syncCursorKey, null), isNotNull);
  });

  test('login dengan data lokal meminta keputusan sebelum menyinkronkan', () async {
    final remote = MemoryRemote();
    final state = await _makeState(remote: remote);
    await state.store.put('transactions', _tx('tx-1').toJson());

    final error = await state.handleAuthLink('https://example.com/bukan-auth');
    expect(error, contains('Data lokal ditemukan'));
    expect(state.syncConfirmPending.value, isTrue);
    expect(remote.pushed, isEmpty);

    await state.keepLocalData();
    expect(state.syncConfirmPending.value, isFalse);
    expect(remote.pushed, isEmpty);
    expect(await state.store.getSetting(syncCursorKey, null), isNull);
  });

  test('setelah menyetujui cloud, sinkronisasi pertama berjalan', () async {
    final remote = MemoryRemote();
    final state = await _makeState(remote: remote);
    await state.store.put('transactions', _tx('tx-1').toJson());

    await state.handleAuthLink('https://example.com/bukan-auth');
    await state.acceptCloudSync();
    expect(remote.pushed, isNotEmpty);
    expect(await state.store.getSetting(syncCursorKey, null), isNotNull);
  });
}
