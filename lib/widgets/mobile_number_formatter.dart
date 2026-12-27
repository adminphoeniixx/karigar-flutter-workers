import 'package:flutter/services.dart';

/// Ten digits, however the number arrives: "+91 98765 43210" or "098765 43210"
/// pasted into the box used to keep the "91" and lose the last two digits, so
/// the OTP went to a stranger's number. No `maxLength` beside it: that cuts a
/// "91" typed by hand at ten digits before the rest can arrive.
class MobileNumberFormatter extends TextInputFormatter {
  const MobileNumberFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 10) {
      digits = digits.replaceFirst(RegExp(r'^(0|0?91|0091)(?=\d{10}$)'), '');
    }
    // "91" typed first by hand: cut at ten it would be a stranger's number.
    final codeBeingTyped = digits.length == 11 && digits.startsWith('91');
    if (digits.length > 10 && !codeBeingTyped) digits = digits.substring(0, 10);
    if (digits == newValue.text) return newValue;
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}
