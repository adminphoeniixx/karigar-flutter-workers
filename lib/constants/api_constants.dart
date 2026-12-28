class ApiConstants {
  ApiConstants._();

  /// Live by default. A test build can point elsewhere with
  /// `--dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1` (as in the
  /// employer app); before 3 Dec 2026 every build talked to live.
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://superkarigar.com/api/v1',
  );

  static const otpSend = '/auth/otp/send';
  static const otpVerify = '/auth/otp/verify';
  static const logout = '/auth/logout';
  static const me = '/auth/me';
  static const account = '/account';
  static const accountDeletion = '$account/deletion';
  static const reference = '/reference';
  static const cities = '/reference/cities';
  static const areas = '/reference/areas';
  static const jobCategories = '/reference/job-categories';
  static const workerProfile = '/worker/profile';
  static const avatar = '/worker/profile/avatar';
  static const availability = '/worker/availability';
  static const feedLocation = '/worker/feed-location';
  static const places = '/places';
  static const appMaintenance = '/app/maintenance';
  static const appUpdate = '/app/update';
  static const jobs = '/jobs';
  static const applications = '/worker/applications';
  static const saved = '/worker/saved';
  static const kyc = '/kyc';
  static const kycDigilocker = '/kyc/digilocker';
  static const notifications = '/notifications';
  static const reviews = '/worker/reviews';
  static const dashboard = '/worker/dashboard';
  static const locale = '/locale';
  static const deviceTokens = '/device-tokens';
  static const resume = '/worker/resume';
  static const resumeBuilder = '$resume/builder';
  static const resumeBuilderDraft = '$resume/builder/draft';
  static const resumeBuilderPreview = '$resume/builder/preview';
  static const resumeFile = '$resume/file';
  static const conversations = '/conversations';
  static const preferences = '/preferences';
  static const sessions = '/auth/sessions';
  static const support = '$baseUrl/support?audience=worker';
  static const legal = '$baseUrl/legal';

  static String job(int jobId) => '$jobs/$jobId';
  static String applyToJob(int jobId) => '$jobs/$jobId/apply';
  static String kycDigilockerStatus(String reference) =>
      '$kycDigilocker/$reference';
  static String saveJob(int jobId) => '$jobs/$jobId/save';
  static String application(int applicationId) =>
      '/applications/$applicationId';
  static String reviewApplication(int applicationId) =>
      '/applications/$applicationId/review';
  static String readNotification(String notificationId) =>
      '$notifications/$notificationId/read';
  static const readAllNotifications = '$notifications/read-all';
  static String conversation(int id) => '$conversations/$id';
  static String conversationMessages(int id) => '$conversations/$id/messages';
  static String conversationRead(int id) => '$conversations/$id/read';
  static String session(String token) => '$sessions/$token';
  static String legalDocument(String key) => '$legal/$key';
}
