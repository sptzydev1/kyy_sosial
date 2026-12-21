import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyy_sosial/main.dart';

void main() {
  testWidgets('Scan kosong -> klik Scan -> Obrolan terkunci -> Profile simpan',
      (WidgetTester tester) async {
    await tester.pumpWidget(const KyySosialApp());

    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Obrolan terkunci. Scan di Wi-Fi yang sama lalu Terima permintaan lawan.'), findsNothing);

    await tester.tap(find.text('Scan').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Obrolan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Obrolan terkunci. Scan di Wi-Fi yang sama lalu Terima permintaan lawan.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'ikyyXD');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('ikyyXD'), findsWidgets);
  });
}
