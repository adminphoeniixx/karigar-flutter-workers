import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karigar_app/widgets/formatted_text.dart';

// A job's description as the employer formatted it on the website or app
// (16 Dec 2026): **bold** and bullet lines.
void main() {
  test('splits paragraphs and bullet lines', () {
    final blocks = FormattedTextParser.blocks(
      '**Need a tailor**\n• Own machine\n- 2 years\n\nCall now.',
    );
    expect(blocks.map((b) => b.bullet), [false, true, true, false]);
    expect(blocks[1].text, 'Own machine');
    expect(blocks[2].text, '2 years');
  });

  test('cuts bold parts and leaves an unpaired mark as typed', () {
    final parts = FormattedTextParser.inline('Pay **₹500** extra, 5 ** 2');
    expect(parts.map((p) => p.text), ['Pay ', '₹500', ' extra, 5 ** 2']);
    expect(parts.map((p) => p.bold), [false, true, false]);
  });

  test('plain text drops the marks', () {
    expect(
      FormattedTextParser.plain('**Tailor**\n* Own machine'),
      'Tailor\n• Own machine',
    );
  });

  testWidgets('shows no asterisks', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: FormattedText('**Bold** line\n• Item one')),
      ),
    );
    expect(find.textContaining('**'), findsNothing);
    expect(find.text('Item one', findRichText: true), findsOneWidget);
  });
}
