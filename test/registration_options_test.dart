import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karigar_app/main.dart';
import 'package:karigar_app/models/api_models.dart';
import 'package:karigar_app/services/api_client.dart';
import 'package:karigar_app/services/worker_api_service.dart';

class ReferenceApi extends WorkerApiService {
  ReferenceApi([this.saved = const {}, this.bySkill = false]);
  final bool bySkill;
  final Map<String, dynamic> saved;
  final requestedStates = <String>[];
  final updates = <Map<String, dynamic>>[];
  int digilockerStarts = 0;
  @override
  Future<List<Map<String, dynamic>>> areas(String state, String city) async => [
    {'name': 'Amer', 'latitude': 26.99, 'longitude': 75.85},
    {'name': 'Musa Nagar', 'latitude': null, 'longitude': null},
    {'name': 'Sanganer', 'latitude': '26.82', 'longitude': '75.79'},
  ];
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
    'job_categories': ['Handmade Jewellery', 'Tailoring', 'AC Repair'],
    'category_skills': bySkill
        ? {
            'Handmade Jewellery': ['Beadwork', 'Kundan work'],
            'Tailoring': ['Cutting', 'Stitching'],
            'AC Repair': <String>[],
          }
        : null,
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
  await tester.enterText(find.byType(TextField).at(1), 'ramesh@example.com');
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
            'email': 'ramesh@example.com',
            'state': 'Rajasthan',
            'city': 'Jaipur',
            'area': 'Sanganer',
            'education': '10th Pass',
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
    await tester.enterText(find.byType(TextField).at(1), '');
    await next(tester);
    expect(find.text('Enter your email address.'), findsOneWidget);
    await fillName(tester);
    await next(tester);
    await next(tester);
    expect(find.text('Where do you want to work?'), findsOneWidget);
    // The name is saved before the place is asked.
    expect(api.updates.single, {
      'name': 'Ramesh Kumar',
      'email': 'ramesh@example.com',
      'gender': 'male',
    });
    await tester.tap(find.text('Select state'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rajasthan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select city'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jaipur').last);
    await tester.pumpAndSettle();
    // The area is asked for too.
    await next(tester);
    expect(find.text('Where do you want to work?'), findsOneWidget);
    await tester.tap(find.text('Select area'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Amer').last);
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
      'email': 'ramesh@example.com',
      'state': 'Rajasthan',
      'city': 'Jaipur',
      'area': 'Sanganer',
      'education': '10th Pass',
      'experience_years': 3,
      'expected_wage': 18000,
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

  testWidgets('state, city and area are found by typing', (tester) async {
    final api = ReferenceApi({
      'name': 'Ramesh Kumar',
      'email': 'ramesh@example.com',
      'gender': 'male',
    });
    await tester.pumpWidget(MaterialApp(home: RegistrationPage(api: api)));
    await tester.pumpAndSettle();
    await next(tester);
    // Each opens only after the one above it.
    await tester.tap(find.text('Select city first'));
    await tester.pumpAndSettle();
    expect(find.text('Search'), findsNothing);
    await tester.tap(find.text('Select state'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'raj');
    await tester.pumpAndSettle();
    expect(find.text('Gujarat'), findsNothing);
    await tester.tap(find.text('Rajasthan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select city'));
    await tester.pumpAndSettle();
    // A town missing from the list can be used as typed.
    await tester.enterText(find.byType(TextField), 'Bassi');
    await tester.pumpAndSettle();
    expect(find.text('Use "Bassi"'), findsOneWidget);
    // Listed towns come before the typed text.
    await tester.enterText(find.byType(TextField), 'jaip');
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Use "jaip"')).dy,
      greaterThan(tester.getTopLeft(find.text('Jaipur')).dy),
    );
    await tester.enterText(find.byType(TextField), 'jai');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jaipur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select area'));
    await tester.pumpAndSettle();
    // Another spelling still finds it.
    await tester.enterText(find.byType(TextField), 'Moosanagar');
    await tester.pumpAndSettle();
    expect(find.text('Musa Nagar'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'sang');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sanganer'));
    await tester.pumpAndSettle();
    // No position of their own yet: nothing is called near.
    expect(find.text('Areas near you'), findsNothing);
    await next(tester);
    expect(api.updates.last, containsPair('area', 'Sanganer'));
    expect(api.updates.last, containsPair('latitude', 26.82));
    expect(api.updates.last, containsPair('location_source', 'area'));
    expect(tester.takeException(), isNull);
  });

  test('areas near a position come first, and a phone pin stays put', () {
    final areas = [
      {'name': 'Amer', 'latitude': 26.99, 'longitude': 75.85},
      {'name': 'Musa Nagar', 'latitude': null, 'longitude': null},
      {'name': 'Sanganer', 'latitude': '26.82', 'longitude': '75.79'},
    ];
    final near = NearbyAreas(areas, 26.821, 75.791);
    expect(near.names, ['Sanganer', 'Amer', 'Musa Nagar']);
    expect(near.closest, ['Sanganer']);
    expect(near.notes['Sanganer'], '0.1 km');
    expect(near.pinFor('Sanganer', fromPhone: true), isNull);
    expect(near.pinFor('Amer', fromPhone: true)?.latitude, 26.99);
    expect(near.pinFor('Sanganer', fromPhone: false)?.latitude, 26.82);
    expect(near.pinFor('Typed Mohalla', fromPhone: true), isNull);
    final far = NearbyAreas(areas, null, null);
    expect(far.names, ['Amer', 'Musa Nagar', 'Sanganer']);
    expect(far.closest, isEmpty);
  });

  testWidgets('skills follow the category, typed ones stay', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = ReferenceApi({
      'name': 'Ramesh Kumar',
      'gender': 'male',
      'email': 'ramesh@example.com',
      'state': 'Rajasthan',
      'city': 'Jaipur',
      'area': 'Sanganer',
      'education': '10th Pass',
      'experience_years': 3,
      'expected_wage': 18000,
      'skills': ['Tailoring', 'Cutting'],
    }, true);
    await tester.pumpWidget(MaterialApp(home: RegistrationPage(api: api)));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    // The saved category is the category, not one of the skills.
    expect(find.text('Tailoring'), findsOneWidget);
    expect(find.text('Stitching'), findsOneWidget);
    expect(find.text('Beadwork'), findsNothing);
    expect(find.text('Mobile Repair'), findsNothing);
    await tester.tap(find.text('Add other skill'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Zip fitting');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tailoring'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Handmade Jewellery'));
    await tester.pumpAndSettle();
    expect(find.text('Cutting'), findsNothing);
    expect(find.text('Zip fitting'), findsOneWidget);
    await tester.tap(find.text('Beadwork'));
    await tester.pumpAndSettle();
    await next(tester);
    // No way around the KYC: DigiLocker, or the number and its photo.
    expect(find.text('Skip for now'), findsNothing);
    expect(find.text('Optional'), findsNothing);
    final saves = api.updates.length;
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Enter your 12-digit Aadhaar number, or verify with DigiLocker.',
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).last, '234123412346');
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();
    expect(find.text('Upload a photo of your Aadhaar card.'), findsOneWidget);
    expect(api.updates.length, saves);
    expect(find.byType(RegistrationPage), findsOneWidget);
    await tester.tap(find.text('Verify with DigiLocker'));
    await tester.pumpAndSettle();
    expect(api.updates.last['skills'], [
      'Handmade Jewellery',
      'Zip fitting',
      'Beadwork',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('education, a skill, experience and salary are compulsory', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = ReferenceApi({
      'name': 'Ramesh Kumar',
      'gender': 'male',
      'email': 'ramesh@example.com',
      'state': 'Rajasthan',
      'city': 'Jaipur',
      'area': 'Sanganer',
      'skills': ['Tailoring'],
      'spoken_languages': ['Hindi'],
    }, true);
    await tester.pumpWidget(MaterialApp(home: RegistrationPage(api: api)));
    await tester.pumpAndSettle();
    Future<void> stopped(String message) async {
      await next(tester);
      expect(find.text(message), findsOneWidget);
      ScaffoldMessenger.of(
        tester.element(find.text('Continue')),
      ).clearSnackBars();
      await tester.pumpAndSettle();
    }

    for (var i = 0; i < 3; i++) {
      await next(tester);
    }
    await stopped('Please select: Education.');
    await tester.tap(find.text('10th Pass'));
    await tester.pumpAndSettle();
    await next(tester);
    // The category alone is not a skill.
    await stopped('Choose at least one skill of your work.');
    await tester.tap(find.text('Cutting'));
    await tester.pumpAndSettle();
    await stopped('Enter your experience in years. Enter 0 if you are new.');
    await tester.enterText(find.byType(TextField).at(0), '0');
    await stopped('Enter the salary you expect.');
    await tester.enterText(find.byType(TextField).at(1), '18000');
    await next(tester);
    expect(find.text('Verify with DigiLocker'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only the KYC left: sign-up opens on it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RegistrationPage(
          api: ReferenceApi({
            'name': 'Ramesh Kumar',
            'gender': 'male',
            'email': 'ramesh@example.com',
            'state': 'Rajasthan',
            'city': 'Jaipur',
            'area': 'Sanganer',
            'education': '10th Pass',
            'skills': ['Tailoring', 'Cutting'],
            'experience_years': 0,
            'expected_wage': 18000,
            'spoken_languages': ['Hindi'],
            'kyc_needed': true,
          }, true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('6/6'), findsOneWidget);
    expect(find.text('Verify with DigiLocker'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('sign-up is unfinished without a name, a state, a city or skills', () {
    final done = {
      'state': 'Rajasthan',
      'city': 'Jaipur',
      'area': 'Sanganer',
      'education': '10th Pass',
      'experience_years': 3,
      'expected_wage': 18000,
      'skills': ['Tailor'],
    };
    expect(WorkerProfileModel(done).signUpUnfinished, isFalse);
    // The KYC is the last step.
    expect(
      WorkerProfileModel({...done, 'kyc_needed': true}).signUpUnfinished,
      isTrue,
    );
    expect(
      WorkerProfileModel({...done, 'kyc_needed': false}).signUpUnfinished,
      isFalse,
    );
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
