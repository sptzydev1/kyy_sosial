import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyy_sosial/main.dart';

void main() {
  testWidgets('Scan kosong -> klik Scan -> Obrolan terkunci -> Profile simpan',
      (WidgetTester tester) async {
    await tester.pumpWidget(const KyySosialApp());

    // Tombol Scan + tab Scan di NavigationBar bisa >= 1
    expect(find.text('Scan'), findsWidgets);
    expect(
      find.text(
        'Obrolan terkunci. Scan di Wi-Fi yang sama lalu Terima permintaan lawan.',
      ),
      findsNothing,
    );

    // Tekan tombol Scan (bukan tab bar)
    await tester.tap(find.widgetWithText(FilledButton, 'Scan'));
    await tester.pumpAndSettle();

    // Pindah ke tab Obrolan
    await tester.tap(find.text('Obrolan').last);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Obrolan terkunci. Scan di Wi-Fi yang sama lalu Terima permintaan lawan.',
      ),
      findsOneWidget,
    );

    // Pindah ke tab Profile & simpan nama baru
    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'ikyyXD');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('ikyyXD'), findsWidgets);
  });
}
