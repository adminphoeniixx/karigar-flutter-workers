import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karigar_app/main.dart';
import 'package:karigar_app/models/api_models.dart';
import 'package:karigar_app/services/worker_api_service.dart';
import 'package:karigar_app/services/feed_location_service.dart';
import 'package:karigar_app/services/api_client.dart';

Map<String, dynamic> jobJson({bool verified = true, double? distance = 3.4}) =>
    {
      'id': 153,
      'title': 'Handloom weaver',
      'category': 'Weaving',
      'wage_label': '₹20,800 – ₹26,000 / monthly',
      'distance_km': distance,
      'employer': {'id': 12, 'name': 'Jaipur Looms', 'verified': verified},
    };

class LocationStub extends FeedLocationService {
  LocationStub(this.position);
  FeedPosition? position;
  int requests = 0;
  @override
  Future<FeedPosition?> current({bool requestPermission = false}) async {
    requests++;
    return position;
  }
}

class DelayedLocationStub extends FeedLocationService {
  final result = Completer<FeedPosition?>();
  @override
  Future<FeedPosition?> current({bool requestPermission = false}) =>
      result.future;
}

class FeedApi extends WorkerApiService {
  final requests = <Map<String, dynamic>>[];
  @override
  Future<ReferenceData> reference() async => ReferenceData.fromJson({
    'job_categories': ['Weaving'],
  });
  @override
  Future<JobPageModel> fetchJobs({
    Map<String, dynamic>? filters,
    int? page,
  }) async {
    requests.add({...?filters, if (page != null) 'page': page});
    final search = filters?['q'] != null;
    return JobPageModel.fromJson({
      'data': [jobJson()],
      'meta': {'current_page': page ?? 1, 'last_page': 2, 'total': 2},
      if (!search)
        'feed': {
          'type': 'for_you',
          'categories': filters?['all'] == 1 ? [] : ['Weaving'],
          'location': filters?['lat'] == null ? 'city' : 'current',
        },
    });
  }
}

class RecordingClient implements ApiClient {
  Map<String, dynamic>? query;
  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    this.query = query;
    return {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class HomeApi extends WorkerApiService {
  HomeApi({this.dashboardJobs = const [], this.available = false});
  final queries = <Map<String, dynamic>?>[];
  final List<Map<String, dynamic>> dashboardJobs;
  final bool available;
  @override
  Future<DashboardModel> fetchDashboard({
    Map<String, dynamic>? location,
  }) async {
    queries.add(location);
    return DashboardModel.fromJson({
      'greeting': 'Aman',
      'profile': {'available': available},
      'stats': {},
      'latest_jobs': dashboardJobs,
    });
  }
}

void main() {
  test('application job uses an amount returned alongside the job', () {
    final application = ApplicationModel.fromJson({
      'id': 44,
      'amount': 24000,
      'wage_type': 'monthly',
      'job': {
        'id': 153,
        'title': 'Handloom weaver',
        'employer': {'id': 12, 'name': 'Jaipur Looms'},
      },
    });

    expect(application.job?.wageLabel, '₹24,000 / monthly');
  });

  test('job wage label supports single amount payloads', () {
    expect(
      jobWageLabel({'amount': '18500', 'payment_type': 'monthly'}),
      '₹18,500 / monthly',
    );
  });

  test('job detail preserves coordinates sent as API decimal strings', () {
    final job = ApiJobModel.fromJson({
      'id': 153,
      'title': 'Handloom weaver',
      'latitude': '26.9124',
      'longitude': '75.7873',
      'employer': {'id': 12, 'name': 'Jaipur Looms'},
    });

    expect(job.latitude, 26.9124);
    expect(job.longitude, 75.7873);
  });

  testWidgets(
    'Home refresh sends fresh coordinates and keeps empty feed empty',
    (tester) async {
      final api = HomeApi();
      final location = LocationStub(const FeedPosition(26.9, 75.7));
      Widget home(int refresh) => MaterialApp(
        home: HomeTab(
          api: api,
          locationService: location,
          refreshToken: refresh,
          onBrowse: () {},
          onAlerts: () {},
          onProfile: () {},
          onUnreadChanged: (_) {},
        ),
      );
      await tester.pumpWidget(home(0));
      await tester.pumpAndSettle();
      expect(api.queries, [
        null,
        {'lat': 26.9, 'lng': 75.7},
      ]);
      location.position = const FeedPosition(27.0, 76.0);
      await tester.pumpWidget(home(1));
      await tester.pumpAndSettle();
      expect(api.queries, [
        null,
        {'lat': 26.9, 'lng': 75.7},
        null,
        {'lat': 27.0, 'lng': 76.0},
      ]);
      expect(find.byType(JobCard), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Home renders jobs from the dashboard array response', (
    tester,
  ) async {
    final api = HomeApi(dashboardJobs: [jobJson()], available: true);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeTab(
          api: api,
          locationService: LocationStub(null),
          onBrowse: () {},
          onAlerts: () {},
          onProfile: () {},
          onUnreadChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Handloom weaver'),
      400,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('Handloom weaver'), findsOneWidget);
  });

  for (final language in ['en', 'hi', 'ta', 'te', 'bn', 'mr']) {
    testWidgets(
      'new feed and monthly apply UI fit small screens in $language',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Widget localized(Widget child) => MaterialApp(
          locale: Locale(language),
          supportedLocales: appLanguages.map(
            (item) => Locale(item.$1 == 'hinglish' ? 'en' : item.$1),
          ),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: child,
        );
        await tester.pumpWidget(
          localized(
            JobsTab(
              api: FeedApi(),
              locationService: LocationStub(const FeedPosition(26.9, 75.7)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(
          localized(Scaffold(body: ApplySheet(onApply: (_, _) async {}))),
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  test('feed parsing preserves exact wage label and nullable distance', () {
    final job = Job.fromApi(ApiJobModel.fromJson(jobJson()));
    expect(job.employerVerified, isTrue);
    expect(job.distanceKm, 3.4);
    expect(job.wage, '₹20,800 – ₹26,000 / monthly');
    expect(
      Job.fromApi(
        ApiJobModel.fromJson(jobJson(verified: false, distance: null)),
      ).distanceKm,
      isNull,
    );
    expect(JobPageModel.fromJson({'data': []}).feed, isNull);
    expect(monthlyProfileWage(800, 'daily'), '20800');
    expect(monthlyProfileWage(100, 'hourly'), '20800');
    expect(monthlyProfileWage('18000.00', 'monthly'), '18000');
  });
  test(
    'job modes use API labels and retain on-site defaults for older jobs',
    () {
      final remote = Job.fromApi(
        ApiJobModel.fromJson({
          ...jobJson(),
          'work_mode': 'both',
          'work_mode_label': 'On-site or from home',
          'interview_mode': 'remote',
          'interview_mode_label': 'Interview on phone / video',
        }),
      );
      expect(remote.workMode, 'both');
      expect(remote.workModeLabel, 'On-site or from home');
      expect(remote.interviewMode, 'remote');
      expect(remote.interviewModeLabel, 'Interview on phone / video');

      final olderJob = Job.fromApi(ApiJobModel.fromJson(jobJson()));
      expect(olderJob.workMode, 'on_site');
      expect(olderJob.workModeLabel, 'At workplace / Site');
      expect(olderJob.interviewModeLabel, 'Interview in person');
    },
  );
  test('dashboard service sends both location coordinates', () async {
    final client = RecordingClient();
    await WorkerApiService(
      client,
    ).fetchDashboard(location: {'lat': 26.9, 'lng': 75.7});
    expect(client.query, {'lat': 26.9, 'lng': 75.7});
  });
  testWidgets('cards only show verification and distance supplied by API', (
    tester,
  ) async {
    for (final verified in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JobCard(
              Job.fromApi(
                ApiJobModel.fromJson(
                  jobJson(verified: verified, distance: verified ? 3.4 : null),
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        find.byType(VerifiedEmployerBadge),
        verified ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('3.4 km away'),
        verified ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('cards show remote work modes and details show both mode chips', (
    tester,
  ) async {
    final job = Job(
      'Handloom weaver',
      'Weaving',
      'Jaipur Looms',
      'Jaipur, Rajasthan',
      '₹20,800 – ₹26,000 / monthly',
      '0',
      2,
      const [],
      '',
      workMode: 'remote',
      workModeLabel: 'Work from home',
      interviewMode: 'remote',
      interviewModeLabel: 'Interview on phone / video',
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: JobCard(job))));
    expect(find.text('Work from home'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(home: JobDetailPage(job)));
    await tester.pumpAndSettle();
    expect(find.text('Work from home'), findsOneWidget);
    expect(find.text('Interview on phone / video'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'feed uses fresh position on open and all toggle retains location',
    (tester) async {
      final api = FeedApi();
      final location = LocationStub(const FeedPosition(26.9, 75.7));
      Widget page(int refresh) => MaterialApp(
        home: JobsTab(
          api: api,
          locationService: location,
          refreshToken: refresh,
        ),
      );
      await tester.pumpWidget(page(0));
      await tester.pumpAndSettle();
      expect(api.requests.last['lat'], 26.9);
      expect(api.requests.last['lng'], 75.7);
      expect(find.text('Jobs for Weaving near you'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(api.requests.last['all'], 1);
      expect(api.requests.last['lat'], 26.9);
      await tester.enterText(find.byType(TextField).first, 'loom');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(api.requests.last['q'], 'loom');
      expect(find.text('Jobs for Weaving near you'), findsNothing);
      location.position = null;
      await tester.pumpWidget(page(1));
      await tester.pumpAndSettle();
      expect(location.requests, 2);
      expect(api.requests.last.containsKey('lat'), isFalse);
      expect(api.requests.last.containsKey('lng'), isFalse);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('jobs load before a slow GPS lookup completes', (tester) async {
    final api = FeedApi();
    final location = DelayedLocationStub();
    await tester.pumpWidget(
      MaterialApp(
        home: JobsTab(api: api, locationService: location),
      ),
    );
    await tester.pump();

    // The fallback feed starts without waiting for GPS.
    expect(api.requests, [{}]);

    location.result.complete(const FeedPosition(26.9, 75.7));
    await tester.pumpAndSettle();
    expect(api.requests.last, {'lat': 26.9, 'lng': 75.7});
  });
  testWidgets('denied location falls back and offers location prompt', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: JobsTab(api: FeedApi(), locationService: LocationStub(null)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Turn on location to see jobs near you'), findsOneWidget);
    expect(find.text('Handloom weaver'), findsOneWidget);
  });

  test(
    'new job requirements use reach, English, and employer-provided values',
    () {
      const job = Job(
        'Tailor',
        'Tailoring',
        'Karigar Fashions',
        'Kanpur, Uttar Pradesh',
        '₹18,000 / month',
        '0',
        2,
        [],
        '',
        details: {
          'job_type': 'part_time',
          'education': '10th_pass',
          'english': 'basic',
          'english_label': 'Basic',
          'languages': ['Hindi', 'Marwari'],
          'assets': ['aadhaar', 'Sewing machine'],
          'asset_labels': ['Aadhaar card', 'Sewing machine'],
          'reach': 'nearby',
          'reach_km': 15,
          'reach_label': 'Karigars within 15 km',
          'incentive_label': 'Up to ₹2,000 a month · Per-piece rate',
        },
      );

      final english = JobRequirements.rows(job, language: 'en');
      expect(english, contains((label: 'English', value: 'Basic')));
      expect(
        english,
        contains((label: 'Karigars from', value: 'Karigars within 15 km')),
      );
      expect(english, contains((label: 'Languages', value: 'Hindi, Marwari')));
      expect(
        english,
        contains((label: 'Must have', value: 'Aadhaar card, Sewing machine')),
      );
      expect(english.map((row) => row.label), isNot(contains('Job type')));
      expect(english.map((row) => row.label), isNot(contains('Education')));
      expect(
        english.map((row) => row.label),
        isNot(contains('Bonus / incentive')),
      );
      expect(
        JobRequirements.incentiveLabel(job, language: 'en'),
        '+ Bonus up to ₹2,000 a month · Per-piece rate',
      );

      final hindi = JobRequirements.rows(job, language: 'hi');
      expect(hindi, contains((label: 'English', value: 'बेसिक')));
      expect(
        hindi,
        contains((label: 'Karigars from', value: '15 किमी के अंदर')),
      );
      expect(
        hindi,
        contains((label: 'Must have', value: 'आधार कार्ड, Sewing machine')),
      );
      expect(
        JobRequirements.incentiveLabel(job, language: 'hinglish'),
        '+ Mahine mein ₹2,000 tak bonus · Per-piece rate',
      );
    },
  );
}
