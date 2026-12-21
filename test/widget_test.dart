import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyy_sosial/main.dart';

void main() {
  testWidgets('Scan -> popup Terima -> Obrolan -> Profile simpan',
      (WidgetTester tester) async {
    await tester.pumpWidget(const KyySosialApp());

    expect(find.text('Rara-iPhone'), findsOneWidget);

    await tester.tap(find.text('Rara-iPhone'));
    await tester.pumpAndSettle();
    expect(find.text('Permintaan Koneksi LAN'), findsOneWidget);

    await tester.tap(find.text('Terima'));
    await tester.pumpAndSettle();
    expect(find.text('Rara-iPhone'), findsWidgets);

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'ikyyXD');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('ikyyXD'), findsWidgets);
  });
}
