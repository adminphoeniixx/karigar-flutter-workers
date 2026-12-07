import 'package:flutter_test/flutter_test.dart';
import 'package:karigar_app/main.dart';

void main() {
  test('a job shows every shift it offers, older jobs their one shift', () {
    expect(
      jobShiftNames({
        'shift': 'day',
        'shifts': ['day', 'overtime'],
      }),
      ['Day shift', 'Overtime ready'],
    );
    expect(jobShiftNames({'shift': 'night', 'shifts': null}), ['Night shift']);
    expect(jobShiftNames({}), isEmpty);
    expect(
      translateAppText('Overtime ready', 'hinglish'),
      isNot('Overtime ready'),
    );
  });
}
