import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rf_uangku/app_state.dart';
import 'package:rf_uangku/main.dart';
import 'package:rf_uangku/models.dart';
import 'package:rf_uangku/store.dart';
import 'package:rf_uangku/update.dart';

Future<void> _mockChannels() async {
  final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/package_info'),
    (call) async => const {
      'appName': 'RF Uangku',
      'packageName': 'app.rf_uangku',
      'version': '1.4.6',
      'buildNumber': '7',
    },
  );
  for (final channel in const [
    MethodChannel('app.rf_uangku/native'),
    MethodChannel('app.rf_uangku/link'),
    MethodChannel('app.rf_uangku/update'),
  ]) {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('shell menampilkan beranda, lima tab, dan pengaturan tanpa PIN',
      (tester) async {
    await _mockChannels();
    final state = AppState(MemoryStore());
    await state.init();
    await tester.pumpWidget(RfUangkuApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text(appName), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    for (final label in ['Beranda', 'Transaksi', 'Rencana', 'Laporan', 'Pengaturan']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    expect(find.text('Cari pengaturan'), findsOneWidget);
    expect(find.text('Profil & Tampilan'), findsOneWidget);
    expect(find.textContaining('PIN'), findsNothing);
    for (final entry in {
      'pengingat': 'Notifikasi & Otomatisasi',
      'groq': 'AI & Sinkronisasi',
      'pembaruan': 'Data & Aplikasi',
    }.entries) {
      await tester.enterText(find.byType(TextField).first, entry.key);
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
    }
    expect(find.text('Versi terpasang 1.4.6+7'), findsOneWidget);
  });

  testWidgets('narasi rilis pembaruan memuat versi lengkap', (tester) async {
    await _mockChannels();
    final state = AppState(MemoryStore());
    await state.init();
    state.setUpdateInfo(const AppRelease(
      tag: 'flutter-v1.4.6-10',
      version: '1.4.6',
      notes: 'Versi 1.4.6+7\n- Sinkronisasi otomatis saat login Google',
      assets: {},
      sha256Sums: '',
    ));
    await tester.pumpWidget(RfUangkuApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'pembaruan');
    await tester.pumpAndSettle();
    expect(find.text('Pembaruan aplikasi'), findsOneWidget);
    expect(find.text('Versi 1.4.6 tersedia'), findsOneWidget);
    expect(find.textContaining('Catatan rilis Versi 1.4.6:'), findsOneWidget);
    expect(find.text('Periksa pembaruan'), findsOneWidget);
  });

  testWidgets('peringatan data lokal muncul dan menawarkan dua pilihan',
      (tester) async {
    await _mockChannels();
    final state = AppState(MemoryStore());
    await state.init();
    await tester.pumpWidget(RfUangkuApp(state: state));
    await tester.pumpAndSettle();

    state.syncConfirmPending.value = true;
    await tester.pumpAndSettle();

    expect(find.text('Data lokal ditemukan'), findsOneWidget);
    expect(find.text('Simpan data lokal'), findsOneWidget);
    expect(find.text('Sinkronkan dari cloud'), findsOneWidget);

    await tester.tap(find.text('Simpan data lokal'));
    await tester.pumpAndSettle();
    expect(find.text('Data lokal ditemukan'), findsNothing);
    expect(state.syncConfirmPending.value, isFalse);
  });
}
