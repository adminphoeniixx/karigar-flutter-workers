import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:karigar_app/main.dart';
import 'package:karigar_app/services/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 27 Dec 2026: karigars got locked out tapping Verify on the same wrong code,
/// and on a phone the keyboard covered that button.
void main() {
  tearDown(() => ApiClient.instance.language = null);

  testWidgets('four digits send the OTP, and a wrong one empties the boxes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    ApiClient.instance.language = () => 'hi';
    final verifies = <http.Request>[];
    final client = MockClient((request) async {
      const headers = {'content-type': 'application/json; charset=utf-8'};
      if (request.url.path.endsWith('/otp/send')) {
        return http.Response('{"cooldown":30}', 200, headers: headers);
      }
      if (request.url.path.endsWith('/otp/verify')) {
        verifies.add(request);
        return http.Response(
          jsonEncode({
            'message': 'x',
            'errors': {
              'otp': ['OTP गलत है।'],
            },
          }),
          422,
          headers: headers,
        );
      }
      return http.Response('{}', 404, headers: headers);
    });

    await http.runWithClient(() async {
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
      await tester.enterText(find.byType(TextField).first, '9876543210');
      await tester.tap(find.byType(PrimaryButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.enterText(find.byType(TextField).first, '482');
      await tester.pump();
      expect(find.text('4'), findsOneWidget);
      expect(verifies, isEmpty);
      // The keyboard hides the button: the fourth digit sends the code.
      await tester.enterText(find.byType(TextField).first, '4821');
      await tester.pump();
      // The "OTP sent" message leaves before the next one comes.
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }, () => client);

    expect(verifies, hasLength(1));
    expect(verifies.single.headers['X-Locale'], 'hi');
    expect(find.text('OTP गलत है।'), findsOneWidget);
    // The boxes are empty again, so the same code is not sent twice.
    expect(find.text('4'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
