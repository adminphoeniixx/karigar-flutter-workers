import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karigar_app/main.dart';
import 'package:karigar_app/widgets/mobile_number_formatter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  String typed(String text) => const MobileNumberFormatter()
      .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text))
      .text;

  test('a pasted number keeps its last ten digits, not the country code', () {
    for (final number in [
      '9876543210',
      '+91 98765 43210',
      '+91-98765-43210',
      '919876543210',
      '098765 43210',
      '0919876543210',
      '00919876543210',
    ]) {
      expect(typed(number), '9876543210', reason: number);
    }
  });

  test('typing is left alone, and an eleventh digit is dropped', () {
    expect(typed('98765'), '98765');
    // A number that really starts with 91.
    expect(typed('9198765432'), '9198765432');
    expect(typed('98765432105'), '9876543210');
  });

  test('91 typed first by hand still ends as the ten digits', () {
    var value = TextEditingValue.empty;
    for (final digit in '919876543210'.split('')) {
      value = const MobileNumberFormatter().formatEditUpdate(
        value,
        TextEditingValue(text: value.text + digit),
      );
    }
    expect(value.text, '9876543210');
  });

  // The box itself also cut at ten, so the formatter never saw the rest.
  testWidgets('the sign-in box takes 91 and the number typed by hand', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          fontFamily: 'Outfit',
          inputDecorationTheme: const InputDecorationTheme(
            fillColor: Colors.white,
          ),
        ),
        home: const LoginPage(),
      ),
    );
    final box = find.byType(TextField).first;
    String shown() => tester.widget<TextField>(box).controller!.text;
    Future<void> typeByHand(String digits) async {
      await tester.enterText(box, '');
      for (final digit in digits.split('')) {
        await tester.enterText(box, shown() + digit);
      }
    }

    await typeByHand('919876543210');
    expect(shown(), '9876543210');
    await typeByHand('98765432105');
    expect(shown(), '9876543210');
  });
}
