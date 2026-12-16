import 'package:flutter/material.dart';

/// A job's description or note as the employer formatted it (16 Dec 2026):
/// **bold** words, and lines starting with "• " (or "- ", "* ") shown as a
/// bulleted list. The same plain-text format the website writes and shows.
class FormattedText extends StatelessWidget {
  const FormattedText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final blocks = FormattedTextParser.blocks(text);
    if (blocks.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          if (blocks[i].bullet)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: base),
                  Expanded(child: _line(blocks[i].text, base)),
                ],
              ),
            )
          else
            _line(blocks[i].text, base),
        ],
      ],
    );
  }

  Widget _line(String line, TextStyle base) => Text.rich(
    TextSpan(
      children: [
        for (final part in FormattedTextParser.inline(line))
          TextSpan(
            text: part.text,
            style: part.bold
                ? base.copyWith(fontWeight: FontWeight.w700)
                : base,
          ),
      ],
    ),
    style: base,
  );
}

/// Reads the format; kept apart from the widget so tests can check it.
class FormattedTextParser {
  static final _bullet = RegExp(r'^\s*(?:•|-|\*)\s+');

  static bool isBullet(String line) => _bullet.hasMatch(line);

  /// Paragraph lines and bullet lines, in order; blank lines dropped (the
  /// gap between blocks stands for them).
  static List<({String text, bool bullet})> blocks(String text) {
    final out = <({String text, bool bullet})>[];
    for (final raw in text.replaceAll('\r\n', '\n').split('\n')) {
      if (raw.trim().isEmpty) continue;
      if (isBullet(raw)) {
        final item = raw.replaceFirst(_bullet, '').trim();
        if (item.isNotEmpty) out.add((text: item, bullet: true));
      } else {
        out.add((text: raw.trimRight(), bullet: false));
      }
    }
    return out;
  }

  /// A line cut into plain and **bold** parts. An unpaired ** stays as typed.
  static List<({String text, bool bold})> inline(String line) {
    final parts = <({String text, bool bold})>[];
    var rest = line;
    while (true) {
      final open = rest.indexOf('**');
      final close = open < 0 ? -1 : rest.indexOf('**', open + 2);
      if (open < 0 || close < 0 || close == open + 2) {
        if (rest.isNotEmpty) parts.add((text: rest, bold: false));
        return parts;
      }
      if (open > 0) parts.add((text: rest.substring(0, open), bold: false));
      parts.add((text: rest.substring(open + 2, close), bold: true));
      rest = rest.substring(close + 2);
    }
  }

  /// The text without its marks, for one-line previews.
  static String plain(String text) => blocks(text)
      .map(
        (block) =>
            (block.bullet ? '• ' : '') +
            inline(block.text).map((part) => part.text).join(),
      )
      .join('\n');
}
