class UserModel {
  const UserModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    this.locale = 'en',
    this.avatarUrl,
  });
  final int id;
  final String name, phone, role, locale;
  final String? avatarUrl;
  bool get isWorker => role.trim().toLowerCase() == 'worker';
  factory UserModel.fromJson(Map<String, dynamic> j) => UserModel(
    id: (j['id'] as num).toInt(),
    name: j['name']?.toString() ?? '',
    phone: j['phone']?.toString() ?? '',
    role: j['role']?.toString() ?? '',
    locale: j['locale']?.toString() ?? 'en',
    avatarUrl: j['avatar_url']?.toString(),
  );
}

class AuthResult {
  const AuthResult({
    required this.token,
    required this.isNew,
    required this.needsRegistration,
    required this.user,
  });
  final String token;
  final bool isNew, needsRegistration;
  final UserModel user;
  static bool _bool(dynamic value) =>
      value == true || value == 1 || value == '1' || value == 'true';

  factory AuthResult.fromJson(Map<String, dynamic> j) => AuthResult(
    token: j['token'].toString(),
    isNew: _bool(j['is_new']),
    needsRegistration: _bool(j['needs_registration']),
    user: UserModel.fromJson(Map<String, dynamic>.from(j['user'] as Map)),
  );
}

class ReferenceData {
  const ReferenceData({
    required this.states,
    required this.skills,
    required this.spokenLanguages,
    required this.educationLevels,
    required this.wageTypes,
    required this.jobCategories,
    required this.verification,
    this.categorySkills = const {},
  });

  /// The skills that belong to each job category.
  final Map<String, List<String>> categorySkills;
  final List<String> states,
      skills,
      spokenLanguages,
      educationLevels,
      wageTypes,
      jobCategories;
  final VerificationReference verification;
  factory ReferenceData.fromJson(Map<String, dynamic> j) {
    List<String> list(String key) =>
        (j[key] as List? ?? []).map((e) => e.toString()).toList();
    return ReferenceData(
      states: list('states'),
      skills: list('skills'),
      spokenLanguages: list('spoken_languages'),
      educationLevels: list('education_levels'),
      wageTypes: list('wage_types'),
      jobCategories: list('job_categories'),
      verification: VerificationReference.fromJson(jsonMap(j['verification'])),
      categorySkills: {
        for (final entry in jsonMap(j['category_skills']).entries)
          if (entry.value is List)
            entry.key: (entry.value as List).map((e) => '$e').toList(),
      },
    );
  }
}

class VerificationAlternate {
  const VerificationAlternate({required this.key, required this.label});
  final String key, label;
  factory VerificationAlternate.fromJson(Json json) => VerificationAlternate(
    key: json['key']?.toString() ?? '',
    label: json['label']?.toString() ?? json['key']?.toString() ?? '',
  );
}

class VerificationDocumentDefinition {
  const VerificationDocumentDefinition({
    required this.key,
    required this.label,
    required this.numberField,
    required this.pattern,
    required this.hint,
    required this.alternates,
  });
  final String key, label, numberField, pattern, hint;
  final List<VerificationAlternate> alternates;
  factory VerificationDocumentDefinition.fromJson(Json json) =>
      VerificationDocumentDefinition(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? json['key']?.toString() ?? '',
        numberField: json['number_field']?.toString() ?? '',
        pattern: json['pattern']?.toString() ?? '',
        hint: json['hint']?.toString() ?? '',
        alternates: jsonList(
          json['alternates'],
        ).map((item) => VerificationAlternate.fromJson(jsonMap(item))).toList(),
      );
}

class VerificationReference {
  const VerificationReference({
    required this.workerDocuments,
    required this.documents,
    this.workerPhotoRequired = false,
  });
  final List<String> workerDocuments;

  /// A typed Aadhaar number needs its photo too (an admin's switch); one
  /// verified through DigiLocker never does.
  final bool workerPhotoRequired;
  final List<VerificationDocumentDefinition> documents;
  factory VerificationReference.fromJson(Json json) => VerificationReference(
    workerPhotoRequired: jsonMap(json['photo_required'])['worker'] == true,
    workerDocuments: jsonList(
      json['worker_documents'],
    ).map((item) => item.toString()).toList(),
    documents: jsonList(json['documents'])
        .map((item) => VerificationDocumentDefinition.fromJson(jsonMap(item)))
        .toList(),
  );
}

class WorkerProfileModel {
  WorkerProfileModel(this.data);
  final Map<String, dynamic> data;
  factory WorkerProfileModel.fromJson(Map<String, dynamic> j) {
    final nested = j['data'];
    return WorkerProfileModel(
      nested is Map ? Map<String, dynamic>.from(nested) : j,
    );
  }
  String get name => data['name']?.toString() ?? '';
  int get completion => (data['completion'] as num?)?.toInt() ?? 0;
  bool get available => data['available'] == true;

  /// "Karigar 0042" is the name the server gives until the karigar types one.
  static bool isStandInName(String name) =>
      RegExp(r'^(Karigar|Worker) \d{4}$').hasMatch(name.trim());

  /// The karigar's own name; empty until they have typed one.
  String get ownName => isStandInName(name) ? '' : name.trim();

  /// Sign-up was left before its end; the KYC is its last step.
  bool get signUpUnfinished => detailsUnfinished || data['kyc_needed'] == true;

  /// The name, the location or the work was never saved.
  bool get detailsUnfinished {
    bool blank(String key) => (data[key]?.toString().trim() ?? '').isEmpty;
    final skills = data['skills'];
    return isStandInName(name) ||
        blank('state') ||
        blank('city') ||
        skills is! List ||
        skills.isEmpty;
  }

  String get fullAddress {
    final suppliedFullAddress =
        data['full_address']?.toString().trim() ??
        data['fullAddress']?.toString().trim();
    if (suppliedFullAddress != null && suppliedFullAddress.isNotEmpty) {
      return suppliedFullAddress;
    }
    return [data['address'], data['city'], data['state']]
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .join(', ');
  }
}

class JobModel {
  JobModel(this.data);
  final Map<String, dynamic> data;
  factory JobModel.fromJson(Map<String, dynamic> j) => JobModel(j);
  int get id => (data['id'] as num).toInt();
  String get title => data['title']?.toString() ?? '';
}

class PageResult<T> {
  const PageResult({
    required this.items,
    required this.meta,
    required this.links,
  });
  final List<T> items;
  final Map<String, dynamic> meta, links;
}

typedef Json = Map<String, dynamic>;

Json jsonMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
List<dynamic> jsonList(dynamic value) => value is List ? value : const [];
int jsonInt(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;
double jsonDouble(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
double? jsonNullableDouble(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value');
bool jsonBool(dynamic value) =>
    value == true || value == 1 || value == '1' || value == 'true';

String jobWageLabel(Json json) {
  String? textValue(Iterable<String> keys) {
    for (final key in keys) {
      final value = json[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  final label = textValue(['wage_label', 'salary_label', 'amount_label']);
  if (label != null) return label;

  String? amount(dynamic value) {
    final raw = value?.toString().trim();
    if (raw == null || raw.isEmpty) return null;
    final number = num.tryParse(raw);
    if (number == null) return raw;
    final plain = number == number.roundToDouble()
        ? number.toInt().toString()
        : number.toString();
    return plain.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  }

  dynamic firstValue(Iterable<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value != null && value.toString().trim().isNotEmpty) return value;
    }
    return null;
  }

  final minimum = amount(
    firstValue(['wage_min', 'salary_min', 'min_wage', 'minimum_wage']),
  );
  final maximum = amount(
    firstValue(['wage_max', 'salary_max', 'max_wage', 'maximum_wage']),
  );
  final singleAmount = amount(
    firstValue(['wage', 'amount', 'wage_amount', 'salary', 'salary_amount']),
  );
  final wageType = textValue(['wage_type', 'salary_type', 'payment_type']);
  final suffix = wageType == null || wageType.isEmpty ? '' : ' / $wageType';
  if (minimum == null && maximum == null && singleAmount == null) {
    return 'Not disclosed';
  }
  if (minimum == null && maximum == null) return '₹$singleAmount$suffix';
  if (minimum == null) return '₹$maximum$suffix';
  if (maximum == null || minimum == maximum) return '₹$minimum$suffix';
  return '₹$minimum – ₹$maximum$suffix';
}

class RatingModel {
  const RatingModel({required this.average, required this.count});
  final double average;
  final int count;
  factory RatingModel.fromJson(Json json) => RatingModel(
    average: jsonDouble(json['average']),
    count: jsonInt(json['count']),
  );
}

class AccountDeletionSummary {
  const AccountDeletionSummary({
    required this.canDelete,
    required this.applications,
    required this.warnings,
    this.blockedMessage,
  });

  final bool canDelete;
  final int applications;
  final List<String> warnings;
  final String? blockedMessage;

  factory AccountDeletionSummary.fromJson(Json json) => AccountDeletionSummary(
    canDelete: jsonBool(json['can_delete']),
    applications: jsonInt(json['applications']),
    warnings: jsonList(
      json['warnings'],
    ).map((item) => item.toString()).toList(),
    blockedMessage: json['blocked_message']?.toString(),
  );
}

class EmployerModel {
  const EmployerModel({
    required this.id,
    required this.name,
    this.verified = false,
  });
  final bool verified;
  final int id;
  final String name;
  factory EmployerModel.fromJson(Json json) => EmployerModel(
    id: jsonInt(json['id']),
    name: json['name']?.toString() ?? '',
    verified: jsonBool(json['verified']),
  );
}

class ApiJobModel {
  const ApiJobModel({
    required this.id,
    required this.title,
    required this.category,
    required this.skills,
    required this.city,
    required this.state,
    required this.locationLabel,
    required this.wageLabel,
    required this.vacancies,
    required this.description,
    required this.createdAgo,
    required this.employer,
    this.latitude,
    this.longitude,
    this.distanceKm,
    this.experienceLabel = '',
    this.shiftHoursLabel = '',
    this.workMode = 'on_site',
    this.workModeLabel = 'At workplace / Site',
    this.interviewMode = 'on_site',
    this.interviewModeLabel = 'Interview in person',
    this.details = const {},
  });
  final double? distanceKm;
  final String experienceLabel, shiftHoursLabel;
  final String workMode, workModeLabel, interviewMode, interviewModeLabel;
  final int id, vacancies;
  final String title, category, city, state, locationLabel, wageLabel;
  final String description, createdAgo;
  final double? latitude, longitude;
  final List<String> skills;
  final EmployerModel employer;

  /// Additional job fields returned by the API. Kept intact because detail
  /// labels are locale-specific and are composed by the presentation layer.
  final Map<String, dynamic> details;
  factory ApiJobModel.fromJson(Json json) => ApiJobModel(
    id: jsonInt(json['id']),
    title: json['title']?.toString() ?? '',
    category: json['category']?.toString() ?? '',
    skills: jsonList(json['skills']).map((e) => e.toString()).toList(),
    city: json['city']?.toString() ?? '',
    state: json['state']?.toString() ?? '',
    locationLabel: json['location_label']?.toString() ?? '',
    wageLabel: jobWageLabel(json),
    vacancies: jsonInt(json['vacancies']),
    description: json['description']?.toString() ?? '',
    createdAgo: json['created_ago']?.toString() ?? '',
    latitude: jsonNullableDouble(json['latitude']),
    longitude: jsonNullableDouble(json['longitude']),
    employer: EmployerModel.fromJson(jsonMap(json['employer'])),
    distanceKm: num.tryParse('${json['distance_km']}')?.toDouble(),
    experienceLabel: json['experience_label']?.toString() ?? '',
    shiftHoursLabel: json['shift_hours_label']?.toString() ?? '',
    workMode: jobModeValue(json['work_mode'], fallback: 'on_site'),
    workModeLabel: jobModeLabel(
      json['work_mode_label'],
      jobModeValue(json['work_mode'], fallback: 'on_site'),
    ),
    interviewMode: jobModeValue(json['interview_mode'], fallback: 'on_site'),
    interviewModeLabel: deriveInterviewModeLabel(
      json['interview_mode_label'],
      jobModeValue(json['interview_mode'], fallback: 'on_site'),
    ),
    details: Map<String, dynamic>.from(json),
  );
}

String jobModeValue(dynamic value, {required String fallback}) {
  final mode = value?.toString().trim();
  return mode == null || mode.isEmpty ? fallback : mode;
}

String jobModeLabel(dynamic label, String mode) {
  final value = label?.toString().trim();
  if (value != null && value.isNotEmpty) return value;
  return switch (mode) {
    'remote' => 'Work from home',
    'both' => 'Both (Site & Home)',
    _ => 'At workplace / Site',
  };
}

String deriveInterviewModeLabel(dynamic label, String mode) {
  final value = label?.toString().trim();
  if (value != null && value.isNotEmpty) return value;
  return mode == 'remote'
      ? 'Interview on phone / video'
      : 'Interview in person';
}

class PaginationModel {
  const PaginationModel({
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });
  final int currentPage, lastPage, total;
  factory PaginationModel.fromJson(Json json) => PaginationModel(
    currentPage: jsonInt(json['current_page']),
    lastPage: jsonInt(json['last_page']),
    total: jsonInt(json['total']),
  );
}

class JobPageModel {
  const JobPageModel({
    required this.jobs,
    required this.pagination,
    this.feed,
    this.unavailable = false,
    this.message,
  });
  final JobFeedModel? feed;
  final List<ApiJobModel> jobs;
  final PaginationModel pagination;
  final bool unavailable;
  final String? message;
  factory JobPageModel.fromJson(Json json) => JobPageModel(
    jobs: jsonList(
      json['data'],
    ).map((e) => ApiJobModel.fromJson(jsonMap(e))).toList(),
    pagination: PaginationModel.fromJson(jsonMap(json['meta'])),
    feed: json['feed'] is Map
        ? JobFeedModel.fromJson(jsonMap(json['feed']))
        : null,
    unavailable: jsonBool(json['unavailable']),
    message: json['message']?.toString(),
  );
}

class JobDetailModel {
  const JobDetailModel({
    required this.job,
    required this.isSaved,
    required this.canApply,
    required this.employerRating,
    this.application,
    this.contactPhone,
    this.contactName,
    this.contactDesignation,
    this.verification,
  });
  final ApiJobModel job;
  final bool isSaved, canApply;
  final ApplicationModel? application;
  final RatingModel employerRating;
  final String? contactPhone, contactName, contactDesignation;
  final VerificationGate? verification;
  factory JobDetailModel.fromJson(Json json) {
    final meta = jsonMap(json['meta']);
    final responseData = jsonMap(json['data']);
    final data = responseData['job'] is Map
        ? jsonMap(responseData['job'])
        : responseData;
    final employer = jsonMap(data['employer']);
    String? phone;
    for (final value in [
      data['contact_phone'],
      data['phone'],
      employer['contact_phone'],
      employer['phone'],
      meta['contact_phone'],
      meta['phone'],
      json['contact_phone'],
    ]) {
      final candidate = value?.toString().trim();
      if (candidate != null && candidate.isNotEmpty) {
        phone = candidate;
        break;
      }
    }
    return JobDetailModel(
      job: ApiJobModel.fromJson(data),
      isSaved: jsonBool(meta['is_saved']),
      canApply: jsonBool(meta['can_apply']),
      employerRating: RatingModel.fromJson(jsonMap(meta['employer_rating'])),
      contactPhone: phone,
      contactName: data['contact_name']?.toString(),
      contactDesignation: data['contact_designation']?.toString(),
      application: meta['application'] is Map
          ? ApplicationModel.fromJson(jsonMap(meta['application']))
          : null,
      verification: meta['verification'] is Map
          ? VerificationGate.fromJson(jsonMap(meta['verification']))
          : null,
    );
  }
}

class ApplicationModel {
  const ApplicationModel({
    required this.id,
    required this.status,
    required this.statusLabel,
    required this.createdAgo,
    this.job,
    this.statusChangedAt,
    this.trackingSteps = const [],
    this.interview,
    this.offer,
    this.canReview = true,
    this.jobClosed = false,
  });
  final int id;
  final String status, statusLabel, createdAgo;
  final ApiJobModel? job;

  /// The employer closed the job, or it ran past its end date.
  final bool jobClosed;
  final String? statusChangedAt;
  final List<TrackingStepModel> trackingSteps;
  final InterviewModel? interview;
  final OfferModel? offer;
  final bool canReview;
  factory ApplicationModel.fromJson(Json json) => ApplicationModel(
    id: jsonInt(json['id']),
    status: json['status']?.toString() ?? '',
    statusLabel:
        json['status_label']?.toString() ?? json['status']?.toString() ?? '',
    createdAgo: json['created_ago']?.toString() ?? '',
    job: _applicationJob(json),
    statusChangedAt: json['status_changed_at']?.toString(),
    trackingSteps: jsonList(
      json['tracking_steps'],
    ).map((e) => TrackingStepModel.fromJson(jsonMap(e))).toList(),
    interview: json['interview'] is Map
        ? InterviewModel.fromJson(jsonMap(json['interview']))
        : null,
    offer: json['offer'] is Map
        ? OfferModel.fromJson(jsonMap(json['offer']))
        : null,
    canReview: jsonBool(json['can_review']),
    jobClosed: json['job'] is Map && jsonBool(jsonMap(json['job'])['closed']),
  );
}

ApiJobModel? _applicationJob(Json application) {
  final nested = application['job'];
  if (nested is! Map) return null;
  final job = jsonMap(nested);
  const wageKeys = [
    'wage_label',
    'salary_label',
    'amount_label',
    'wage_min',
    'wage_max',
    'salary_min',
    'salary_max',
    'wage',
    'amount',
    'wage_amount',
    'salary',
    'salary_amount',
    'wage_type',
    'salary_type',
    'payment_type',
  ];
  for (final key in wageKeys) {
    final current = job[key];
    if (current == null || current.toString().trim().isEmpty) {
      final fallback = application[key];
      if (fallback != null && fallback.toString().trim().isNotEmpty) {
        job[key] = fallback;
      }
    }
  }
  return ApiJobModel.fromJson(job);
}

class InterviewModel {
  const InterviewModel({
    required this.atLabel,
    required this.mode,
    required this.note,
  });
  final String atLabel, mode, note;
  factory InterviewModel.fromJson(Json j) => InterviewModel(
    atLabel: j['at_label']?.toString() ?? '',
    mode: j['mode']?.toString() ?? '',
    note: j['note']?.toString() ?? '',
  );
}

class OfferModel {
  const OfferModel({
    required this.wage,
    required this.startDate,
    required this.message,
    this.wageLabel = '',
    this.startDateLabel = '',
    this.address = '',
    this.contactName = '',
    this.contactPhone = '',
  });
  final double wage;
  final String startDate, message;

  /// Ready to show: "₹24,700 / month", "27 Nov 2026". Empty when the hire
  /// came without them (older hires), so the card skips the line instead of
  /// printing "₹0 /month •".
  final String wageLabel, startDateLabel;
  final String address, contactName, contactPhone;
  factory OfferModel.fromJson(Json j) => OfferModel(
    wage: jsonDouble(j['wage']),
    startDate: j['start_date']?.toString() ?? '',
    message: j['message']?.toString() ?? '',
    wageLabel: j['wage_label']?.toString() ?? '',
    startDateLabel: j['start_date_label']?.toString() ?? '',
    address: j['address']?.toString() ?? '',
    contactName: j['contact_name']?.toString() ?? '',
    contactPhone: j['contact_phone']?.toString() ?? '',
  );
}

class ResumeModel {
  const ResumeModel({
    required this.name,
    required this.uploadedAgo,
    required this.characters,
    required this.maxCharacters,
    this.source,
  });
  final String name, uploadedAgo;
  final int characters, maxCharacters;
  final String? source;
  factory ResumeModel.fromJson(Json j) => ResumeModel(
    name: j['name']?.toString() ?? 'Resume.pdf',
    uploadedAgo: j['uploaded_ago']?.toString() ?? '',
    characters: jsonInt(j['characters']),
    maxCharacters: jsonInt(j['max_characters']),
    source: j['source']?.toString(),
  );
}

class PreferencesModel {
  const PreferencesModel({
    required this.theme,
    required this.jobAlerts,
    required this.messageAlerts,
  });
  final String theme;
  final bool jobAlerts, messageAlerts;
  factory PreferencesModel.fromJson(Json j) => PreferencesModel(
    theme: j['theme']?.toString() ?? 'system',
    jobAlerts: jsonBool(j['job_alerts']),
    messageAlerts: jsonBool(j['message_alerts']),
  );
}

class ConversationModel {
  const ConversationModel({
    required this.id,
    required this.otherParty,
    required this.unread,
    required this.lastMessageAt,
    this.lastMessage = '',
    this.lastSentByMe = false,
    this.job,
  });
  final int id, unread;
  final String otherParty, lastMessageAt;
  // The latest message, for the list ("You: …" when the karigar sent it).
  final String lastMessage;
  final bool lastSentByMe;
  final ApiJobModel? job;
  factory ConversationModel.fromJson(Json j) => ConversationModel(
    id: jsonInt(j['id']),
    // The server sends the other person as `participant`; reading only
    // `other_party` showed "Employer" on every chat.
    otherParty:
        (jsonMap(j['participant'])['name'] ?? jsonMap(j['other_party'])['name'])
            ?.toString() ??
        'Employer',
    unread: jsonInt(j['unread']),
    lastMessageAt: j['last_message_at']?.toString() ?? '',
    lastMessage: jsonMap(j['last_message'])['body']?.toString() ?? '',
    lastSentByMe: jsonMap(j['last_message'])['sent_by_me'] == true,
    job: j['job'] is Map ? ApiJobModel.fromJson(jsonMap(j['job'])) : null,
  );
}

class MessageModel {
  const MessageModel({
    required this.id,
    required this.body,
    required this.mine,
    required this.createdAt,
  });
  final int id;
  final String body, createdAt;
  final bool mine;
  factory MessageModel.fromJson(Json j, {int? currentUserId}) {
    final sender = jsonMap(j['sender']);
    final explicitMine = j.containsKey('mine')
        ? jsonBool(j['mine'])
        : j.containsKey('is_mine')
        ? jsonBool(j['is_mine'])
        : null;
    final senderRole = (sender['role'] ?? j['sender_role'] ?? j['sender_type'])
        ?.toString()
        .toLowerCase();
    final senderId = jsonInt(j['sender_id'] ?? j['user_id'] ?? sender['id']);
    final sentByCurrentUser =
        currentUserId != null && senderId != 0 && senderId == currentUserId;
    return MessageModel(
      id: jsonInt(j['id']),
      body: j['body']?.toString() ?? '',
      mine: sentByCurrentUser || (explicitMine ?? senderRole == 'worker'),
      createdAt: j['created_at']?.toString() ?? '',
    );
  }

  MessageModel asMine() =>
      MessageModel(id: id, body: body, mine: true, createdAt: createdAt);
}

class ConversationPageModel {
  const ConversationPageModel({
    required this.conversations,
    required this.unreadTotal,
    this.pagination = const PaginationModel(
      currentPage: 1,
      lastPage: 1,
      total: 0,
    ),
  });
  final List<ConversationModel> conversations;
  final int unreadTotal;
  final PaginationModel pagination;
  factory ConversationPageModel.fromJson(Json j) => ConversationPageModel(
    conversations: jsonList(
      j['conversations'] ?? j['data'],
    ).map((e) => ConversationModel.fromJson(jsonMap(e))).toList(),
    unreadTotal: jsonInt(j['unread_total']),
    pagination: PaginationModel.fromJson(jsonMap(j['meta'])),
  );
}

class ConversationDetailModel {
  const ConversationDetailModel({
    required this.conversation,
    required this.messages,
    this.pagination = const PaginationModel(
      currentPage: 1,
      lastPage: 1,
      total: 0,
    ),
  });
  final ConversationModel conversation;
  final List<MessageModel> messages;

  /// Page 1 holds the newest messages; higher pages are older ones.
  final PaginationModel pagination;
  factory ConversationDetailModel.fromJson(Json j, {int? currentUserId}) =>
      ConversationDetailModel(
        pagination: PaginationModel.fromJson(jsonMap(j['meta'])),
        conversation: ConversationModel.fromJson(jsonMap(j['conversation'])),
        messages:
            jsonList(
                  j['messages'] is Map
                      ? jsonMap(j['messages'])['data']
                      : j['messages'],
                )
                .map(
                  (e) => MessageModel.fromJson(
                    jsonMap(e),
                    currentUserId: currentUserId,
                  ),
                )
                .toList(),
      );
}

class SessionModel {
  const SessionModel({
    required this.id,
    required this.device,
    required this.current,
    required this.lastUsedAgo,
  });
  final String id, device, lastUsedAgo;
  final bool current;
  factory SessionModel.fromJson(Json j) => SessionModel(
    id: j['id']?.toString() ?? '',
    device: j['device']?.toString() ?? 'Unknown device',
    current: jsonBool(j['current']),
    lastUsedAgo: j['last_used_ago']?.toString() ?? '',
  );
}

class TrackingStepModel {
  const TrackingStepModel({
    required this.key,
    required this.state,
    this.at,
    this.result,
  });
  final String key, state;
  final String? at, result;
  factory TrackingStepModel.fromJson(Json json) => TrackingStepModel(
    key: json['key']?.toString() ?? '',
    state: json['state']?.toString() ?? 'upcoming',
    at: json['at']?.toString(),
    result: json['result']?.toString(),
  );
}

class ApplicationPageModel {
  const ApplicationPageModel({
    required this.applications,
    required this.pagination,
  });
  final List<ApplicationModel> applications;
  final PaginationModel pagination;
  factory ApplicationPageModel.fromJson(Json json) => ApplicationPageModel(
    applications: jsonList(
      json['data'],
    ).map((e) => ApplicationModel.fromJson(jsonMap(e))).toList(),
    pagination: PaginationModel.fromJson(jsonMap(json['meta'])),
  );
}

class KycModel {
  const KycModel({
    required this.status,
    required this.maskedPan,
    required this.maskedAadhaar,
    this.remarks,
    this.statusLabel = '',
    this.documents = const [],
  });
  final String status, maskedPan, maskedAadhaar;
  final String? remarks;
  final String statusLabel;
  final List<KycDocumentRecord> documents;
  factory KycModel.fromJson(Json json) => KycModel(
    status: json['status']?.toString() ?? 'not_submitted',
    maskedPan: json['masked_pan']?.toString() ?? '',
    maskedAadhaar: json['masked_aadhaar']?.toString() ?? '',
    remarks: json['remarks']?.toString(),
    statusLabel: json['status_label']?.toString() ?? '',
    documents: jsonList(
      json['documents'],
    ).map((item) => KycDocumentRecord.fromJson(jsonMap(item))).toList(),
  );
}

class VerificationGate {
  const VerificationGate({
    required this.required,
    required this.status,
    required this.canApply,
    this.message = '',
  });
  final bool required, canApply;
  final String status, message;
  factory VerificationGate.fromJson(Json json) => VerificationGate(
    required: jsonBool(json['required']),
    status: json['status']?.toString() ?? '',
    canApply: jsonBool(json['can_apply']),
    message: json['message']?.toString() ?? '',
  );
}

class DigilockerModel {
  const DigilockerModel({
    required this.available,
    required this.verified,
    this.name = '',
    this.maskedAadhaar = '',
  });
  final bool available, verified;
  final String name, maskedAadhaar;
  factory DigilockerModel.fromJson(Json json) => DigilockerModel(
    available: jsonBool(json['available']),
    verified: jsonBool(json['verified']),
    name: json['name']?.toString() ?? json['aadhaar_name']?.toString() ?? '',
    maskedAadhaar: json['masked_aadhaar']?.toString() ?? '',
  );
}

class KycDocumentRecord {
  const KycDocumentRecord({
    required this.type,
    required this.label,
    required this.missing,
    this.number,
    this.hasFile = false,
    this.alternate,
  });
  final String type, label;
  final bool missing, hasFile;
  final String? number;
  final KycAlternateRecord? alternate;
  factory KycDocumentRecord.fromJson(Json json) => KycDocumentRecord(
    type: json['type']?.toString() ?? '',
    label: json['label']?.toString() ?? json['type']?.toString() ?? '',
    missing: jsonBool(json['missing']),
    number: json['number']?.toString(),
    hasFile: jsonBool(json['has_file']),
    alternate: json['alternate'] is Map
        ? KycAlternateRecord.fromJson(jsonMap(json['alternate']))
        : null,
  );
}

class KycAlternateRecord {
  const KycAlternateRecord({
    required this.type,
    required this.label,
    this.number,
    required this.hasFile,
    this.reason,
  });
  final String type, label;
  final String? number, reason;
  final bool hasFile;
  factory KycAlternateRecord.fromJson(Json json) => KycAlternateRecord(
    type: json['type']?.toString() ?? '',
    label: json['label']?.toString() ?? json['type']?.toString() ?? '',
    number: json['number']?.toString(),
    hasFile: jsonBool(json['has_file']),
    reason: json['reason']?.toString(),
  );
}

class KycResponse {
  const KycResponse({
    this.kyc,
    this.requiredDocuments = const [],
    this.digilocker,
    this.verification,
  });
  final KycModel? kyc;
  final List<String> requiredDocuments;
  final DigilockerModel? digilocker;
  final VerificationGate? verification;
  factory KycResponse.fromJson(Json json) => KycResponse(
    kyc: json['kyc'] is Map ? KycModel.fromJson(jsonMap(json['kyc'])) : null,
    requiredDocuments: jsonList(
      json['required_documents'],
    ).map((item) => item.toString()).toList(),
    digilocker: json['digilocker'] is Map
        ? DigilockerModel.fromJson(jsonMap(json['digilocker']))
        : null,
    verification: json['verification'] is Map
        ? VerificationGate.fromJson(jsonMap(json['verification']))
        : null,
  );
}

class NotificationModel {
  const NotificationModel({
    required this.id,
    required this.type,
    required this.message,
    required this.url,
    required this.read,
    required this.createdAgo,
  });
  final String id, type, message, url, createdAgo;
  final bool read;
  factory NotificationModel.fromJson(Json json) => NotificationModel(
    id: json['id']?.toString() ?? '',
    type: json['type']?.toString() ?? '',
    message: json['message']?.toString() ?? '',
    url: json['url']?.toString() ?? '',
    read: jsonBool(json['read']),
    createdAgo: json['created_ago']?.toString() ?? '',
  );
}

class ReviewModel {
  const ReviewModel({
    required this.id,
    required this.rating,
    required this.comment,
    required this.createdAgo,
    required this.reviewer,
    this.jobTitle,
  });
  final int id, rating;
  final String comment, createdAgo;
  final EmployerModel reviewer;
  final String? jobTitle;
  factory ReviewModel.fromJson(Json json) => ReviewModel(
    id: jsonInt(json['id']),
    rating: jsonInt(json['rating']),
    comment: json['comment']?.toString() ?? '',
    createdAgo:
        json['created_ago']?.toString() ?? json['created_at']?.toString() ?? '',
    reviewer: EmployerModel.fromJson(
      jsonMap(json['reviewer'] ?? json['employer']),
    ),
    jobTitle: json['job'] is Map
        ? jsonMap(json['job'])['title']?.toString()
        : null,
  );
}

class DashboardStatsModel {
  const DashboardStatsModel({
    required this.availableJobs,
    required this.applications,
    required this.savedJobs,
    required this.kycStatusLabel,
    required this.kycStatus,
    required this.profileCompletion,
    required this.unreadNotifications,
  });
  final int availableJobs,
      applications,
      savedJobs,
      profileCompletion,
      unreadNotifications;
  final String kycStatusLabel;
  final String? kycStatus;
  factory DashboardStatsModel.fromJson(Json json) => DashboardStatsModel(
    availableJobs: jsonInt(json['available_jobs']),
    applications: jsonInt(json['applications']),
    savedJobs: jsonInt(json['saved_jobs']),
    kycStatusLabel: json['kyc_status_label']?.toString() ?? '',
    kycStatus: json['kyc_status']?.toString(),
    profileCompletion: jsonInt(json['profile_completion']),
    unreadNotifications: jsonInt(json['unread_notifications']),
  );
}

class DashboardModel {
  const DashboardModel({
    required this.greeting,
    required this.profile,
    required this.stats,
    required this.latestJobs,
    required this.verificationEnabled,
    this.feedLocation,
  });
  final String greeting;
  final WorkerProfileModel profile;
  final DashboardStatsModel stats;
  final List<ApiJobModel> latestJobs;
  final bool verificationEnabled;
  final Map<String, dynamic>? feedLocation;
  factory DashboardModel.fromJson(Json json) {
    // The dashboard returns its five latest jobs as a plain array.  Keep the
    // old wrapped shape as a compatibility fallback for older API snapshots.
    final latest = json['latest_jobs'];
    return DashboardModel(
      greeting: json['greeting']?.toString() ?? '',
      profile: WorkerProfileModel.fromJson(jsonMap(json['profile'])),
      stats: DashboardStatsModel.fromJson(jsonMap(json['stats'])),
      latestJobs: jsonList(
        latest is Map ? latest['data'] : latest,
      ).map((e) => ApiJobModel.fromJson(jsonMap(e))).toList(),
      verificationEnabled: jsonBool(
        jsonMap(json['features'])['verification_enabled'],
      ),
      feedLocation: json['feed_location'] is Map
          ? jsonMap(json['feed_location'])
          : null,
    );
  }
}

class MeModel {
  const MeModel({required this.user, required this.unreadNotifications});
  final UserModel user;
  final int unreadNotifications;
  factory MeModel.fromJson(Json json) => MeModel(
    user: UserModel.fromJson(jsonMap(json['user'])),
    unreadNotifications: jsonInt(json['unread_notifications']),
  );
}

class SavedJobModel {
  const SavedJobModel({required this.id, required this.job});
  final int id;
  final ApiJobModel job;
  factory SavedJobModel.fromJson(Json json) => SavedJobModel(
    id: jsonInt(json['id']),
    job: ApiJobModel.fromJson(jsonMap(json['job'] ?? json)),
  );
}

class NotificationPageModel {
  const NotificationPageModel({
    required this.notifications,
    required this.unread,
    required this.pagination,
  });
  final List<NotificationModel> notifications;
  final int unread;
  final PaginationModel pagination;
  factory NotificationPageModel.fromJson(Json json) {
    final page = jsonMap(json['notifications']);
    return NotificationPageModel(
      notifications: jsonList(
        page['data'],
      ).map((e) => NotificationModel.fromJson(jsonMap(e))).toList(),
      unread: jsonInt(json['unread']),
      pagination: PaginationModel.fromJson(jsonMap(page['meta'])),
    );
  }
}

class ReviewPageModel {
  const ReviewPageModel({
    required this.reviews,
    required this.summary,
    required this.pagination,
  });
  final List<ReviewModel> reviews;
  final RatingModel summary;
  final PaginationModel pagination;
  factory ReviewPageModel.fromJson(Json json) {
    final page = json['reviews'] is Map ? jsonMap(json['reviews']) : json;
    return ReviewPageModel(
      reviews: jsonList(
        page['data'],
      ).map((e) => ReviewModel.fromJson(jsonMap(e))).toList(),
      summary: RatingModel.fromJson(jsonMap(json['summary'])),
      pagination: PaginationModel.fromJson(jsonMap(page['meta'])),
    );
  }
}

class LocaleModel {
  const LocaleModel({required this.locale, required this.supported});
  final String locale;
  final List<dynamic> supported;
  factory LocaleModel.fromJson(Json json) => LocaleModel(
    locale: json['locale']?.toString() ?? 'en',
    supported: jsonList(json['supported']),
  );
}

/// Canonical display options for API values with inconsistent case/spacing.
/// Preserve a saved legacy value if the reference list no longer contains it.
class ProfileDropdownOptions {
  ProfileDropdownOptions(Iterable<String> options, String? saved) {
    final canonical = <String, String>{};
    for (final option in options) {
      final value = option.trim();
      if (value.isNotEmpty) canonical.putIfAbsent(_key(value), () => value);
    }
    final value = saved?.trim();
    if (value != null && value.isNotEmpty) {
      selected = canonical.putIfAbsent(_key(value), () => value);
    }
    items = canonical.values.toList();
  }
  static String _key(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  late final List<String> items;
  String? selected;
}

class JobFeedModel {
  const JobFeedModel({
    required this.type,
    required this.categories,
    required this.location,
    this.locationLabel,
  });
  final String type, location;
  final String? locationLabel;
  final List<String> categories;
  factory JobFeedModel.fromJson(Json json) => JobFeedModel(
    type: json['type']?.toString() ?? 'for_you',
    location: json['location']?.toString() ?? 'none',
    locationLabel: json['location_label']?.toString(),
    categories: jsonList(
      json['categories'],
    ).map((value) => value.toString()).toList(),
  );
}

String monthlyProfileWage(dynamic value, dynamic type) {
  final amount = num.tryParse(value?.toString() ?? '');
  if (amount == null) return '';
  final monthly =
      amount *
      switch (type?.toString().trim().toLowerCase()) {
        'daily' => 26,
        'hourly' => 208,
        _ => 1,
      };
  return monthly == monthly.roundToDouble()
      ? monthly.toInt().toString()
      : monthly.toString();
}
