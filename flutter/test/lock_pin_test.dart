import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rf_uangku/app_state.dart';
import 'package:rf_uangku/screens/lock.dart';
import 'package:rf_uangku/store.dart';
import 'package:rf_uangku/ui_common.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('id_ID'));

  setUp(() {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/package_info'),
      (call) async => const {
        'appName': 'RF Uangku',
        'packageName': 'app.rf_uangku',
        'version': '1.4.5',
        'buildNumber': '6',
      },
    );
    for (final channel in const [
      MethodChannel('app.rf_uangku/native'),
      MethodChannel('app.rf_uangku/link'),
    ]) {
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => null);
    }
  });

  testWidgets('PIN lebih dari 4 digit dan lebih dari 8 digit tetap bisa dibuka',
      (tester) async {
    final state = AppState(MemoryStore());
    await state.init();
    const pin = '12345678901234';
    await state.setPin(pin);
    await state.lock();
    await tester.pumpWidget(MaterialApp(home: LockScreen(state: state)));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(OutlinedButton), findsNWidgets(11));
    expect(state.locked, isTrue);

    for (final d in pin.split('')) {
      await tester.tap(find.widgetWithText(OutlinedButton, d).first);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(find.text('+2'), findsOneWidget);
    await tester.tap(find.text('Buka aplikasi'));
    await tester.pumpAndSettle();
    expect(state.locked, isFalse);
  });

  testWidgets('PIN 4 digit salah memberi pesan dan tetap menerima digit lanjutan',
      (tester) async {
    final state = AppState(MemoryStore());
    await state.init();
    await state.setPin('123456');
    await tester.pumpWidget(MaterialApp(home: LockScreen(state: state)));
    await tester.pumpAndSettle();

    for (final d in '1234'.split('')) {
      await tester.tap(find.widgetWithText(OutlinedButton, d).first);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Jika PIN lebih panjang'), findsOneWidget);
    for (final d in '56'.split('')) {
      await tester.tap(find.widgetWithText(OutlinedButton, d).first);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(state.locked, isFalse);
  });

  testWidgets('askText numeric hanya menerima angka', (tester) async {
    String? result;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await askText(context,
                  title: 'PIN baru', label: 'PIN', obscure: true, numeric: true);
            },
            child: const Text('Buka'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType, TextInputType.number);
    expect(field.inputFormatters, isNotNull);
    expect(field.inputFormatters!.single, isA<FilteringTextInputFormatter>());
    await tester.enterText(find.byType(TextField), '12a34');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(result, '1234');
  });
}
