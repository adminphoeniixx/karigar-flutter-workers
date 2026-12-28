import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karigar_app/main.dart';
import 'package:karigar_app/models/api_models.dart';
import 'package:karigar_app/services/api_client.dart';
import 'package:karigar_app/services/worker_api_service.dart';

class ReferenceApi extends WorkerApiService {
  ReferenceApi([this.saved = const {}]);
  final Map<String, dynamic> saved;
  final requestedStates = <String>[];
  final updates = <Map<String, dynamic>>[];
  int digilockerStarts = 0;
  @override
  Future<Map<String, dynamic>> startDigilocker() async {
    digilockerStarts++;
    throw ApiException('DigiLocker is closed.', statusCode: 422);
  }

  @override
  Future<WorkerProfileModel> profile() async => WorkerProfileModel(saved);
  @override
  Future<WorkerProfileModel> updateProfile(Map<String, dynamic> values) async {
    updates.add(values);
    return WorkerProfileModel(values);
  }

  @override
  Future<ReferenceData> reference() async => ReferenceData.fromJson({
    'states': ['Rajasthan', 'Gujarat'],
    'skills': ['Solar Panel Installation', 'Mobile Repair'],
    'job_categories': ['Handmade Jewellery'],
    'spoken_languages': ['Hindi', 'Gujarati'],
  });
  @override
  Future<List<String>> cities(String state) async {
    requestedStates.add(state);
    return state == 'Rajasthan' ? ['Jaipur'] : ['Surat'];
  }
}

Future<void> next(WidgetTester tester) async {
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
}

Future<void> fillName(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).first, 'Ramesh Kumar');
  await tester.tap(find.text('Male'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('registration loads API skills and categories', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RegistrationPage(
          api: ReferenceApi({
            'name': 'Ramesh Kumar',
            'gender': 'male',
            'state': 'Rajasthan',
            'city': 'Jaipur',
          }),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    expect(find.text('Solar Panel Installation'), findsOneWidget);
    expect(find.text('Mobile Repair'), findsOneWidget);
    await tester.tap(find.text('Select category'));
    await tester.pumpAndSettle();
    expect(find.text('Handmade Jewellery'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing state clears the previous city', (tester) async {
    final api = ReferenceApi();
    await tester.pumpWidget(MaterialApp(home: RegistrationPage(api: api)));
    await tester.pumpAndSettle();
    await fillName(tester);
    await next(tester);
    await tester.tap(find.text('Select state'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rajasthan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select city'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jaipur').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rajasthan').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gujarat').last);
    await tester.pumpAndSettle();
    expect(api.requestedStates, ['Rajasthan', 'Gujarat']);
    expect(find.text('Jaipur'), findsNothing);
    expect(find.text('Select city'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the location step needs state and city, and saves them', (
    tester,
  ) async {
    final api = ReferenceApi({'name': 'Karigar 0042'});
    await tester.pumpWidget(MaterialApp(home: RegistrationPage(api: api)));
    await tester.pumpAndSettle();
    // The server's stand-in name is not shown as a real one.
    expect(find.text('Karigar 0042'), findsNothing);
    await next(tester);
    expect(find.text("What's your name?"), findsOneWidget);
    await fillName(tester);
    await next(tester);
    await next(tester);
    expect(find.text('Where do you want to work?'), findsOneWidget);
    // The name is saved before the place is asked.
    expect(api.updates.single, {'name': 'Ramesh Kumar', 'gender': 'male'});
    await tester.tap(find.text('Select state'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rajasthan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select city'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jaipur').last);
    await tester.pumpAndSettle();
    await next(tester);
    expect(find.text('Which languages do you speak?'), findsOneWidget);
    expect(api.updates.last, containsPair('state', 'Rajasthan'));
    expect(api.updates.last, containsPair('city', 'Jaipur'));
    expect(api.updates.last, containsPair('name', 'Ramesh Kumar'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last step offers DigiLocker and saves the profile first', (
    tester,
  ) async {
    final api = ReferenceApi({
      'name': 'Ramesh Kumar',
      'gender': 'male',
      'state': 'Rajasthan',
      'city': 'Jaipur',
      'skills': ['Mobile Repair'],
      'spoken_languages': ['Hindi'],
    });
    await tester.pumpWidget(MaterialApp(home: RegistrationPage(api: api)));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await next(tester);
    }
    expect(find.text('Or enter Aadhaar number instead'), findsOneWidget);
    await tester.tap(find.text('Verify with DigiLocker'));
    await tester.pumpAndSettle();
    expect(api.updates.last, containsPair('skills', ['Mobile Repair']));
    expect(api.digilockerStarts, 1);
    // It could not be opened: said so, and the form is still there.
    expect(find.text('DigiLocker is closed.'), findsOneWidget);
    expect(find.text('Verify with DigiLocker'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('sign-up is unfinished without a name, a state, a city or skills', () {
    final done = {
      'state': 'Rajasthan',
      'city': 'Jaipur',
      'skills': ['Tailor'],
    };
    expect(WorkerProfileModel(done).signUpUnfinished, isFalse);
    expect(
      WorkerProfileModel({...done, 'name': 'Karigar 8379'}).signUpUnfinished,
      isTrue,
    );
    expect(
      WorkerProfileModel({...done, 'city': null}).signUpUnfinished,
      isTrue,
    );
    expect(
      WorkerProfileModel({...done, 'skills': []}).signUpUnfinished,
      isTrue,
    );
  });
}
