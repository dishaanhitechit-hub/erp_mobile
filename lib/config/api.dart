class ApiConfig {
  /// Shown in Profile. The same as in pubspec.yaml (a test compares them).
  static const String appVersion = '1.2.1';

  /// One page for Edox and Edox Flow; also the link in Play Console.
  static const String privacyPolicy = 'https://dishaanhitech.com/privacy-policy';

  // Same backend as erp-frontend (src/config/api.config.js)
  // Overridable for local testing only: --dart-define=ERP_API=http://10.0.2.2:5099
  static const String baseUrl = String.fromEnvironment('ERP_API', defaultValue: 'https://132.154.156.82/api');

  /// Web ERP (print pages live at $webUrl/print/<doc>/<uuid>).
  static const String webUrl = String.fromEnvironment('ERP_WEB', defaultValue: 'https://132.154.156.82');

  static const String login        = '/auth/login';
  static const String projectList  = '/setting/project-list';
  static const String enterProject = '/project/enter'; // + /{projectCode}
  static const String me           = '/auth/me';
  static const String userFile     = '/auth/user-file'; // + /{userId}/profile

  // Consent
  static const String consentStatus = '/auth/consent/status'; // GET
  static const String consentAccept = '/auth/consent/accept'; // POST
}
