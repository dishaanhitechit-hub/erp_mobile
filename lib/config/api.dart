class ApiConfig {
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

  // MIS — same endpoints as the web (erp-frontend API_ENDPOINTS.MIS / HR.PERFORMANCE)
  static const String misTasks      = '/mis/tasks';          // GET ?scope=mine … · POST · /{id} · /{id}/status · /{id}/comments
  static const String misFollowups  = '/mis/followups';      // GET ?scope=mine|supervised|involved · /{id} · /{id}/start|handoff|return|close|reject|assign
  static const String misCompliance = '/mis/compliance';     // GET ?period=month|week
  static const String misSprints    = '/mis/sprints';        // GET ?projectCode=&status= (Boards + follow-ups)
  static const String misWorkItems  = '/mis/work-items';     // Boards: GET list/tree · /{id} PUT · /{id}/state PATCH
  static const String scoreMe       = '/hr/performance/score/me'; // GET ?period=month|week
  static const String employeeMe    = '/hr/employee/me';

  // Consent
  static const String consentStatus = '/auth/consent/status'; // GET
  static const String consentAccept = '/auth/consent/accept'; // POST
}
