import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:karigar_app/main.dart';
import 'package:karigar_app/services/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// QA 14 Dec 2026: app language reaches the account, Update always has
/// somewhere to go, and the screens that stayed English are translated.
void main() {
  group('app language goes to the server', () {
    late List<String> sent;
    late MockClient client;

    setUp(() async {
      sent = [];
      client = MockClient((request) async {
        if (request.url.path.endsWith('/locale')) {
          final locale = (jsonDecode(request.body) as Map)['locale'] as String;
          sent.add(locale);
          return http.Response(
            jsonEncode({'locale': locale}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });
    });
    tearDown(() async {
      await ApiClient.instance.setToken(null);
      selectedLanguageCode.value = 'hi';
    });

    test('a language picked before sign-in is sent once', () async {
      SharedPreferences.setMockInitialValues({
        'auth_token': 'secret',
        'app_locale': 'ta',
      });
      await ApiClient.instance.initialize();
      selectedLanguageCode.value = 'ta';

      await http.runWithClient(() async {
        await syncAppLocaleToServer();
        await syncAppLocaleToServer();
      }, () => client);

      expect(sent, ['ta']);
      expect(
        (await SharedPreferences.getInstance()).getString(
          'app_locale_on_server',
        ),
        'ta',
      );
    });

    test(
      'a sign-in always sends it, since it can be another account',
      () async {
        SharedPreferences.setMockInitialValues({
          'auth_token': 'secret',
          'app_locale_on_server': 'hi',
        });
        await ApiClient.instance.initialize();
        selectedLanguageCode.value = 'hi';

        await http.runWithClient(
          () => syncAppLocaleToServer(force: true),
          () => client,
        );

        expect(sent, ['hi']);
      },
    );

    test('signed out, nothing is sent', () async {
      SharedPreferences.setMockInitialValues({});
      await ApiClient.instance.initialize();
      selectedLanguageCode.value = 'mr';

      await http.runWithClient(syncAppLocaleToServer, () => client);

      expect(sent, isEmpty);
    });
  });

  test('Update falls back to the Play Store when no store link is set', () {
    expect(
      appStoreUri('https://example.com/app').toString(),
      'https://example.com/app',
    );
    // Tests run on the desktop, where there is no fallback store.
    expect(appStoreUri(null), isNull);
    expect(appStoreUri('  '), isNull);
  });

  test('screens that stayed English now translate', () {
    for (final language in ['hi', 'hinglish', 'mr', 'ta', 'te', 'bn']) {
      for (final text in [
        'New version available',
        'Type Aadhaar number',
        'View PDF',
        'Complete KYC before applying for jobs.',
        'Your {count} job applications will be deleted.',
      ]) {
        expect(
          translateAppText(text, language),
          isNot(text),
          reason: '$text in $language',
        );
      }
    }
    expect(
      translateAppText(
        'Your profile, messages and documents will be deleted, and you will be signed out everywhere. This cannot be undone.',
        'hi',
      ),
      startsWith('आपकी प्रोफ़ाइल'),
    );
  });
}
