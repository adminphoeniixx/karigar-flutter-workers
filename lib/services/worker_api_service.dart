import 'dart:async';
import 'dart:io';
import 'meta_events_service.dart';
import '../constants/api_constants.dart';
import '../models/api_models.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'india_locations.dart';

class WorkerApiService {
  WorkerApiService([ApiClient? client]) : _api = client ?? ApiClient.instance;
  final ApiClient _api;
  Map<String, dynamic> _payload(Map<String, dynamic> response) {
    final data = response['data'];
    return data is Map ? Map<String, dynamic>.from(data) : response;
  }

  Future<ReferenceData> reference() async {
    final data = _payload(await _api.get(ApiConstants.reference));
    data['states'] = IndiaLocations.merge(
      (data['states'] as List? ?? []).map((value) => value.toString()),
      await IndiaLocations.states(),
    );
    return ReferenceData.fromJson(data);
  }

  Future<List<String>> cities(String state) async {
    final bundled = await IndiaLocations.cities(state);
    try {
      final data = _payload(
        await _api.get(ApiConstants.cities, query: {'state': state}),
      );
      return IndiaLocations.merge(
        (data['cities'] as List? ?? []).map((value) => value.toString()),
        bundled,
      );
    } on ApiException catch (error) {
      // Authentication failures must not be hidden by the offline fallback.
      if (bundled.isEmpty ||
          error.statusCode == 401 ||
          error.statusCode == 403) {
        rethrow;
      }
      return bundled;
    }
  }

  /// The areas of one city, each with its map point when known.
  Future<List<Map<String, dynamic>>> areas(String state, String city) async {
    final data = _payload(
      await _api.get(ApiConstants.areas, query: {'state': state, 'city': city}),
    );
    return (data['areas'] as List? ?? const [])
        .whereType<Map>()
        .map((area) => Map<String, dynamic>.from(area))
        .toList();
  }

  Future<List<String>> jobCategories() async =>
      ((_payload(await _api.get(ApiConstants.jobCategories)))['job_categories']
                  as List? ??
              [])
          .map((e) => e.toString())
          .toList();
  Future<WorkerProfileModel> profile() async => WorkerProfileModel.fromJson(
    _payload(await _api.get(ApiConstants.workerProfile)),
  );
  Future<WorkerProfileModel> updateProfile(Map<String, dynamic> values) async =>
      WorkerProfileModel.fromJson(
        _payload(await _api.patch(ApiConstants.workerProfile, values)),
      );
  Future<String?> uploadAvatar(File image) async => (await _api.multipart(
    ApiConstants.avatar,
    {},
    {'avatar': image},
  ))['avatar_url']?.toString();
  Future<bool> setAvailability(bool value) async =>
      (await _api.patch(ApiConstants.availability, {
        'available': value,
      }))['available'] ==
      true;
  Future<Map<String, dynamic>> feedLocation() =>
      _api.get(ApiConstants.feedLocation);
  Future<Map<String, dynamic>> searchPlaces(String query) =>
      _api.get(ApiConstants.places, query: {'q': query});
  Future<Map<String, dynamic>> setFeedLocation({
    required double latitude,
    required double longitude,
    String? label,
  }) => _api.put(ApiConstants.feedLocation, {
    'latitude': latitude,
    'longitude': longitude,
    if (label?.trim().isNotEmpty == true) 'label': label!.trim(),
  });

  /// Back to the pin on the karigar's profile (QA 4 Dec 2026).
  Future<Map<String, dynamic>> useProfileFeedLocation() =>
      _api.put(ApiConstants.feedLocation, {'profile': true});
  Future<Map<String, dynamic>> clearFeedLocation() =>
      _api.delete(ApiConstants.feedLocation);
  Future<Map<String, dynamic>> dashboard({
    Map<String, dynamic>? location,
  }) async => _payload(await _api.get(ApiConstants.dashboard, query: location));
  Future<DashboardModel> fetchDashboard({
    Map<String, dynamic>? location,
  }) async => DashboardModel.fromJson(await dashboard(location: location));
  Future<Map<String, dynamic>> jobs({
    Map<String, dynamic>? filters,
    int? page,
  }) => _api.get(ApiConstants.jobs, query: {...?filters, 'page': ?page});
  Future<JobPageModel> fetchJobs({
    Map<String, dynamic>? filters,
    int? page,
  }) async => JobPageModel.fromJson(await jobs(filters: filters, page: page));
  Future<Map<String, dynamic>> job(int id) => _api.get(ApiConstants.job(id));
  Future<JobDetailModel> fetchJob(int id) async =>
      JobDetailModel.fromJson(await job(id));
  Future<Map<String, dynamic>> apply(
    int jobId, {
    String? coverNote,
    num? expectedWage,
  }) async {
    final response = await _api.post(ApiConstants.applyToJob(jobId), {
      'cover_note': ?coverNote,
      'expected_wage': ?expectedWage,
    });
    unawaited(MetaEventsService.instance.applicationSubmitted(jobId));
    return response;
  }

  Future<Map<String, dynamic>> applications({String? status, int? page}) =>
      _api.get(
        ApiConstants.applications,
        query: {
          if (status != null && status.isNotEmpty) 'status': status,
          'page': ?page,
        },
      );
  Future<ApplicationPageModel> fetchApplications({
    String? status,
    int? page,
  }) async => ApplicationPageModel.fromJson(
    await applications(status: status, page: page),
  );
  Future<void> withdraw(int applicationId) async {
    await _api.delete(ApiConstants.application(applicationId));
    unawaited(MetaEventsService.instance.applicationWithdrawn());
  }

  Future<Map<String, dynamic>> savedJobs({int? page}) =>
      _api.get(ApiConstants.saved, query: {'page': ?page});
  Future<List<SavedJobModel>> fetchSavedJobs({int? page}) async => jsonList(
    (await savedJobs(page: page))['data'],
  ).map((e) => SavedJobModel.fromJson(jsonMap(e))).toList();

  /// The dashboard counter can be cached briefly.  The profile uses this
  /// endpoint so its saved-jobs label always agrees with the Saved Jobs page.
  Future<int> fetchSavedJobCount() async {
    final response = await savedJobs();
    final meta = response['meta'];
    if (meta is Map && meta['total'] is num) {
      return (meta['total'] as num).toInt();
    }
    return jsonList(response['data']).length;
  }

  Future<bool> toggleSaved(int jobId) async {
    final saved =
        (await _api.post(ApiConstants.saveJob(jobId)))['saved'] == true;
    unawaited(
      saved
          ? MetaEventsService.instance.jobSaved(jobId)
          : MetaEventsService.instance.jobUnsaved(jobId),
    );
    return saved;
  }

  Future<Map<String, dynamic>> kyc() => _api.get(ApiConstants.kyc);
  Future<KycResponse> fetchKycResponse() async =>
      KycResponse.fromJson(await kyc());
  Future<KycModel?> fetchKyc() async => (await fetchKycResponse()).kyc;

  Future<Map<String, dynamic>> submitKyc({
    required String aadhaar,
    File? aadhaarDoc,
  }) => _api.multipart(
    ApiConstants.kyc,
    {'aadhaar_number': aadhaar},
    {'aadhaar_doc': ?aadhaarDoc},
  );
  Future<Map<String, dynamic>> submitKycDocuments(
    Map<String, String> fields,
    Map<String, File> files,
  ) => _api.multipart(ApiConstants.kyc, fields, files);
  Future<Map<String, dynamic>> startDigilocker() =>
      _api.post(ApiConstants.kycDigilocker);
  Future<Map<String, dynamic>> digilockerStatus(String reference) =>
      _api.get(ApiConstants.kycDigilockerStatus(reference));
  Future<Map<String, dynamic>> notifications({int? page}) =>
      _api.get(ApiConstants.notifications, query: {'page': ?page});
  Future<List<NotificationModel>> fetchNotifications({int? page}) async {
    final response = await notifications(page: page);
    final paginated = jsonMap(response['notifications']);
    return jsonList(
      paginated['data'],
    ).map((e) => NotificationModel.fromJson(jsonMap(e))).toList();
  }

  Future<NotificationPageModel> fetchNotificationPage({int? page}) async =>
      NotificationPageModel.fromJson(await notifications(page: page));
  Future<int> readNotification(String id) async =>
      ((await _api.post(ApiConstants.readNotification(id)))['unread'] as num?)
          ?.toInt() ??
      0;
  Future<int> readAllNotifications() async =>
      ((await _api.post(ApiConstants.readAllNotifications))['unread'] as num?)
          ?.toInt() ??
      0;
  Future<Map<String, dynamic>> reviews({int? page}) =>
      _api.get(ApiConstants.reviews, query: {'page': ?page});
  Future<List<ReviewModel>> fetchReviews({int? page}) async {
    final response = await reviews(page: page);
    final paginated = response['reviews'] is Map
        ? jsonMap(response['reviews'])
        : response;
    return jsonList(
      paginated['data'],
    ).map((e) => ReviewModel.fromJson(jsonMap(e))).toList();
  }

  Future<ReviewPageModel> fetchReviewPage({int? page}) async =>
      ReviewPageModel.fromJson(await reviews(page: page));
  Future<void> reviewEmployer(
    int applicationId,
    int rating, {
    String? comment,
  }) async {
    await _api.post(ApiConstants.reviewApplication(applicationId), {
      'rating': rating,
      'comment': ?comment,
    });
    unawaited(MetaEventsService.instance.employerReviewSubmitted());
  }

  Future<String> setLocale(String locale) async =>
      (await _api.post(ApiConstants.locale, {
        'locale': locale,
      }))['locale']?.toString() ??
      locale;
  Future<LocaleModel> updateLocale(String locale) async => LocaleModel.fromJson(
    await _api.post(ApiConstants.locale, {'locale': locale}),
  );
  Future<ResumeModel?> fetchResume() async {
    final value = (await _api.get(ApiConstants.resume))['resume'];
    return value is Map ? ResumeModel.fromJson(jsonMap(value)) : null;
  }

  Future<ResumeModel> uploadResume(File file) async => ResumeModel.fromJson(
    jsonMap(
      (await _api.multipart(ApiConstants.resume, {}, {
        'resume': file,
      }))['resume'],
    ),
  );
  Future<void> removeResume() async {
    await _api.delete(ApiConstants.resume);
  }

  /// Returns the pre-filled builder form and, when available, the last AI resume.
  Future<Map<String, dynamic>> resumeBuilder() async =>
      _payload(await _api.get(ApiConstants.resumeBuilder));

  Future<Map<String, dynamic>> draftResume(Map<String, dynamic> values) async =>
      _payload(await _api.post(ApiConstants.resumeBuilderDraft, values));

  Future<Map<String, dynamic>> saveBuiltResume(
    Map<String, dynamic> values,
  ) async => _payload(await _api.post(ApiConstants.resumeBuilder, values));

  Future<List<int>> previewBuiltResume(Map<String, dynamic> values) =>
      _api.postBytes(ApiConstants.resumeBuilderPreview, values);

  Future<File> downloadResumePdf() async {
    final bytes = await _api.getBytes(ApiConstants.resumeFile);
    final file = File('${Directory.systemTemp.path}/super-karigar-resume.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<PreferencesModel> fetchPreferences() async =>
      PreferencesModel.fromJson(
        jsonMap((await _api.get(ApiConstants.preferences))['preferences']),
      );
  Future<PreferencesModel> updatePreferences(
    Map<String, dynamic> values,
  ) async => PreferencesModel.fromJson(
    jsonMap(
      (await _api.patch(ApiConstants.preferences, values))['preferences'],
    ),
  );
  Future<Map<String, dynamic>> support() => _api.get(ApiConstants.support);
  Future<Map<String, dynamic>> legal() => _api.get(ApiConstants.legal);
  Future<Map<String, dynamic>> legalDocument(String key) =>
      _api.get(ApiConstants.legalDocument(key));
  Future<ConversationPageModel> fetchConversations({int? page}) async =>
      ConversationPageModel.fromJson(
        await _api.get(ApiConstants.conversations, query: {'page': ?page}),
      );
  Future<ConversationModel> openConversation({
    required int employerId,
    required int jobId,
    String? body,
  }) async => ConversationModel.fromJson(
    jsonMap(
      (await _api.post(ApiConstants.conversations, {
        'employer_id': employerId,
        'job_id': jobId,
        if (body?.trim().isNotEmpty == true) 'body': body!.trim(),
      }))['conversation'],
    ),
  );

  /// The signed-in worker's id, to tell their own messages apart. Asked for
  /// once per sign-in rather than on every chat refresh.
  static int? _currentUserId;
  static void forgetCurrentUser() => _currentUserId = null;

  Future<ConversationDetailModel> fetchConversation(int id, {int? page}) async {
    final results = await Future.wait<dynamic>([
      _api.get(ApiConstants.conversation(id), query: {'page': ?page}),
      if (_currentUserId == null) AuthService(_api).me(),
    ]);
    if (results.length > 1) _currentUserId = (results[1] as UserModel).id;
    return ConversationDetailModel.fromJson(
      results[0] as Map<String, dynamic>,
      currentUserId: _currentUserId,
    );
  }

  Future<MessageModel> sendMessage(int id, String body) async =>
      MessageModel.fromJson(
        jsonMap(
          (await _api.post(ApiConstants.conversationMessages(id), {
            'body': body.trim(),
          }))['message'],
        ),
      ).asMine();
  Future<List<SessionModel>> fetchSessions() async => jsonList(
    (await _api.get(ApiConstants.sessions))['sessions'],
  ).map((e) => SessionModel.fromJson(jsonMap(e))).toList();
  Future<void> removeSession(String id) async {
    await _api.delete(ApiConstants.session(Uri.encodeComponent(id)));
  }
}
