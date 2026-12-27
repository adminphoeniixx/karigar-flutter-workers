import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:karigar_app/main.dart';
import 'package:karigar_app/services/india_locations.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _theme = ThemeData(
  fontFamily: 'Outfit',
  inputDecorationTheme: const InputDecorationTheme(fillColor: Colors.white),
);

/// A server that has [kyc] on file and says whether a photo is needed.
MockClient _kycServer(
  List<http.BaseRequest> posts, {
  required bool photoRequired,
  Map<String, Object?>? kyc,
}) => MockClient.streaming((request, body) async {
  final bytes = await body.toBytes();
  if (request.method == 'POST') {
    posts.add(request);
    _sentBodies.add(utf8.decode(bytes, allowMalformed: true));
  }
  final answer = request.url.path.endsWith('/reference')
      ? {
          'verification': {
            'worker_documents': ['aadhaar'],
            'photo_required': {'employer': true, 'worker': photoRequired},
            'documents': [
              {
                'key': 'aadhaar',
                'label': 'Aadhaar card',
                'number_field': 'aadhaar_number',
                'pattern': r'^\d{12}$',
                'hint': '12 digits',
                'alternates': <Object>[],
              },
            ],
          },
        }
      : {'kyc': kyc, 'message': 'Sent.'};
  return http.StreamedResponse(
    Stream.value(utf8.encode(jsonEncode(answer))),
    200,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
});

final _sentBodies = <String>[];

/// Real files are read outside the test's own clock.
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

class _OnePhoto extends FilePicker {
  _OnePhoto(this.path);
  final String path;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult([PlatformFile(name: 'card.jpg', size: 4, path: path)]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The towns kept in the app are a real file, read once for every test.
  setUpAll(IndiaLocations.states);

  // 27 Dec 2026: the sheet left no room for the keyboard, so on a small phone
  // a karigar typed the salary without seeing it.
  testWidgets('the salary boxes stay above the keyboard on a small phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1440);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<Object?>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                builder: (_) => const JobsApiFilterSheet(
                  states: ['Delhi'],
                  skills: ['Tailoring'],
                  categories: ['Tailoring'],
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final maximum = find.widgetWithText(TextField, 'Maximum');
    await tester.ensureVisible(maximum);
    await tester.tap(maximum);
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    await tester.pumpAndSettle();

    // 720 high, less a keyboard of 300.
    expect(tester.getRect(maximum).bottom, lessThanOrEqualTo(420));
    expect(tester.getRect(maximum).top, greaterThanOrEqualTo(0));
  });

  for (final required in [true, false]) {
    testWidgets('the Aadhaar photo is ${required ? 'needed' : 'optional'}'
        ' when the server says so', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final posts = <http.BaseRequest>[];

      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(theme: _theme, home: const KycPage()),
        );
        await _until(tester, () => find.text('Submit').evaluate().isNotEmpty);

        expect(
          find.text(
            required
                ? 'Upload Aadhaar photo / PDF'
                : 'Upload Aadhaar photo / PDF (optional)',
          ),
          findsOneWidget,
        );
        // Twelve digits and nothing else, on the number keyboard.
        await tester.enterText(
          find.byType(TextField).first,
          '2341 2341 2346 99',
        );
        expect(find.text('234123412346'), findsOneWidget);
        await tester.ensureVisible(find.text('Submit'));
        await tester.tap(find.text('Submit'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }, () => _kycServer(posts, photoRequired: required));

      expect(posts, hasLength(required ? 0 : 1));
      expect(
        find.text('Upload a photo of your Aadhaar card.'),
        required ? findsOneWidget : findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  // 13 of the first 21 karigars sent a number and no photo, and the page
  // gave them no way to add it while they waited.
  for (final hasPhoto in [false, true]) {
    testWidgets('a waiting KYC ${hasPhoto ? 'with' : 'without'} its photo '
        '${hasPhoto ? 'asks for nothing' : 'takes just the photo'}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final dir = Directory.systemTemp.createTempSync('kyc_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final photo = File('${dir.path}/card.jpg')
        ..writeAsBytesSync([1, 2, 3, 4]);
      FilePicker.platform = _OnePhoto(photo.path);
      final posts = <http.BaseRequest>[];
      _sentBodies.clear();
      final server = _kycServer(
        posts,
        photoRequired: false,
        kyc: {
          'status': 'pending',
          'status_label': 'Waiting for review',
          'documents': [
            {
              'type': 'aadhaar',
              'label': 'Aadhaar card',
              'missing': false,
              'number': 'XXXX XXXX 2346',
              'has_file': hasPhoto,
            },
          ],
        },
      );

      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(theme: _theme, home: const KycPage()),
        );
        await _until(
          tester,
          () => find.text('Waiting for review').evaluate().isNotEmpty,
        );
        expect(find.byType(TextField), findsNothing);
        expect(
          find.text('Aadhaar photo is missing'),
          hasPhoto ? findsNothing : findsOneWidget,
        );
        if (hasPhoto) return;

        await tester.tap(find.text('Upload Aadhaar photo / PDF'));
        await tester.pumpAndSettle();
        expect(find.text('Take photo'), findsOneWidget);
        await tester.tap(find.text('Choose a PDF file'));
        await tester.pump(const Duration(milliseconds: 500));
        await _until(tester, () => find.text('card.jpg').evaluate().isNotEmpty);
        await tester.tap(find.text('Send photo'));
        await _until(tester, () => posts.isNotEmpty);
        await tester.pump(const Duration(milliseconds: 300));
      }, () => server);

      expect(posts, hasLength(hasPhoto ? 0 : 1));
      if (!hasPhoto) {
        expect(_sentBodies.single, contains('name="aadhaar_doc"'));
        expect(_sentBodies.single, isNot(contains('aadhaar_number')));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
