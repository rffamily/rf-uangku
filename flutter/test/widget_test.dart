import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rf_uangku/app_state.dart';
import 'package:rf_uangku/main.dart';
import 'package:rf_uangku/models.dart';
import 'package:rf_uangku/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('shell menampilkan beranda dan lima tab aksesibel', (tester) async {
    for (final channel in const [
      MethodChannel('app.rf_uangku/native'),
      MethodChannel('app.rf_uangku/link'),
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
          (call) async {
        return null;
      });
    }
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
  });
}
