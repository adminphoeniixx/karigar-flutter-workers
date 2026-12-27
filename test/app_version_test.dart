import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:karigar_app/services/app_launch_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The app always said it was 1.0.0, so raising the latest version in the
  // admin panel would have shown the update message on the newest build too.
  test('the update check sends the version that is installed', () async {
    PackageInfo.setMockInitialValues(
      appName: 'Super Karigar',
      packageName: 'com.superkarigar.workerapp',
      version: '1.0.3',
      buildNumber: '24',
      buildSignature: '',
    );
    Uri? asked;
    final client = MockClient((request) async {
      asked = request.url;
      return http.Response(jsonEncode({'update_available': false}), 200);
    });
    await http.runWithClient(() => AppLaunchService().update(), () => client);

    expect(asked!.queryParameters['version'], '1.0.3');
    expect(asked!.queryParameters['app'], 'worker');
  });

  test('no version is typed into the code by hand', () {
    final typed = RegExp(r"v\d+\.\d+\.\d+'|'\d+\.\d+\.\d+'");
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.contains('app_version.dart')) continue;
      expect(
        typed.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: '${file.path} has a fixed app version',
      );
    }
  });
}
