import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mitbiz_app/features/transaksi/widgets/static_qris_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

// PNG 1x1 piksel
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

void main() {
  bool? result;

  setUpAll(() => initializeDateFormatting('id_ID'));
  setUp(() => result = null);

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () async =>
                          result = await showStaticQris(
                            context,
                            total: 21000,
                            tenantId: 't1',
                          ),
                  child: const Text('bayar'),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('bayar'));
    await tester.pumpAndSettle();
  }

  testWidgets('gambar tersimpan: tampil, Sudah Dibayar mengembalikan true', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'static_qris_t1': _png});
    await open(tester);

    expect(find.text('Rp 21.000'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Ganti gambar'), findsOneWidget);

    await tester.tap(find.text('Sudah Dibayar'));
    await tester.pumpAndSettle();
    expect(result, true);
  });

  testWidgets('belum ada gambar: minta pilih, Sudah Dibayar nonaktif', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await open(tester);

    expect(find.byType(Image), findsNothing);
    expect(find.text('Pilih gambar QRIS dari galeri'), findsOneWidget);
    final paid = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Sudah Dibayar'),
    );
    expect(paid.onPressed, isNull);

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(result, false);
  });

  testWidgets('gambar milik tenant lain tidak dipakai', (tester) async {
    SharedPreferences.setMockInitialValues({'static_qris_t2': _png});
    await open(tester);
    expect(find.byType(Image), findsNothing);
  });
}
