import '../config/api.dart';
import 'api_service.dart';

/// MIS on mobile: own Self Tasks, follow-ups handed to me, my performance score.
/// Thin wrappers over [ApiService] (same backend + token as the web app).
/// Lists are not tied to the selected project (projectScoped: false) — "my work"
/// spans every project, exactly like the web My Profile page.
class MisApi {
  MisApi._();
  static final instance = MisApi._();
  final _api = ApiService.instance;

  // ── self tasks ──
  /// scope: 'my_all' (everything I am in) · 'self' (only tasks I created) · 'team_task'
  /// (team tasks I created or am in) · 'mine' (my own non-team tasks — running clock, My Work)
  Future<List<Map<String, dynamic>>> myTasks({String? status, String scope = 'mine'}) async {
    final d = await _api.get(ApiConfig.misTasks, projectScoped: false,
        params: {'scope': scope, 'perPage': '200', if (status != null && status.isNotEmpty) 'status': status});
    final fetched = DateTime.now().millisecondsSinceEpoch;
    return [for (final t in _items(d)) {...t, '_fetchedAt': fetched}];
  }

  /// One page of [myTasks] (load as you scroll).
  Future<PageData> myTasksPage({String? status, required String scope, required int page, required int limit}) async {
    final p = await _api.getPage(ApiConfig.misTasks, projectScoped: false, page: page, limit: limit,
        params: {'scope': scope, if (status != null && status.isNotEmpty) 'status': status});
    final fetched = DateTime.now().millisecondsSinceEpoch;
    return PageData([for (final t in _items(p.data)) {...t, '_fetchedAt': fetched}], total: p.total, hasNext: p.hasNext, savedAt: p.savedAt);
  }

  /// One page of [followups].
  Future<PageData> followupsPage(String scope, {String? boardStatus, required int page, required int limit}) =>
      _api.getPage(ApiConfig.misFollowups, projectScoped: false, page: page, limit: limit,
          params: {'scope': scope, if (boardStatus != null) 'boardStatus': boardStatus});

  Future<Map<String, dynamic>> taskStats() async =>
      _map(await _api.get('${ApiConfig.misTasks}/stats', projectScoped: false, params: {'scope': 'mine'}));

  Future<Map<String, dynamic>> task(int id) async =>
      {..._map(await _api.get('${ApiConfig.misTasks}/$id', projectScoped: false)),
        '_fetchedAt': DateTime.now().millisecondsSinceEpoch};

  /// New Self Task. [projectCode] null = company-level (no project).
  /// [ownerUserId] null = myself; another user needs EDIT rights over them.
  Future<void> createTask({
    required String title,
    String? dueDate, String? dueTime, String? startDate, String? startTime,
    double? estimatedHours, String priority = 'Scheduled', String? description,
    String? projectCode, int? ownerUserId, int? handoverUserId, List<String> tags = const [],
  }) =>
      _api.post(ApiConfig.misTasks, body: {
        'title': title,
        'priority': priority,
        'projectCode': projectCode,
        if (dueDate != null) 'dueDate': dueDate,
        if (dueTime != null) 'dueTime': dueTime,
        if (startDate != null) 'startDate': startDate,
        if (startTime != null) 'startTime': startTime,
        if (estimatedHours != null) 'estimatedHours': estimatedHours,
        if (description != null && description.isNotEmpty) 'description': description,
        if (ownerUserId != null) 'ownerUserId': ownerUserId,
        if (handoverUserId != null) 'handoverUserId': handoverUserId,
        if (tags.isNotEmpty) 'tags': tags,
      });

  /// Soft delete (creator or a permitted manager; refused once Done/locked).
  Future<void> deleteTask(int id) => _api.delete('${ApiConfig.misTasks}/$id');

  /// {isSuperAdmin, canViewOthers, canEditOthers} — decides "Assign to".
  Future<Map<String, dynamic>> taskAccess() async =>
      _map(await _api.get('${ApiConfig.misTasks}/access', projectScoped: false));

  /// People I may give a task to (purpose 'handover': anyone in the project).
  Future<List<Map<String, dynamic>>> taskAssignable(String? projectCode, {String? purpose}) async {
    final d = await _api.get('${ApiConfig.misTasks}/assignable-users', projectScoped: false, params: {
      if (projectCode != null) 'projectCode': projectCode,
      if (purpose != null) 'purpose': purpose,
    });
    return d is List ? [for (final x in d) Map<String, dynamic>.from(x as Map)] : [];
  }

  // work timer + Done lock
  Future<void> startTask(int id) => _api.post('${ApiConfig.misTasks}/$id/start');
  Future<void> requestReopen(int id, String reason) =>
      _api.post('${ApiConfig.misTasks}/$id/reopen-request', body: {'reason': reason});
  Future<void> reopenTask(int id, {String? note}) =>
      _api.post('${ApiConfig.misTasks}/$id/reopen', body: {if (note != null && note.isNotEmpty) 'note': note});
  Future<List<Map<String, dynamic>>> reopenRequests({String scope = 'decide'}) async {
    final d = await _api.get('${ApiConfig.misTasks}/reopen-requests', projectScoped: false, params: {'scope': scope});
    return d is List ? [for (final x in d) Map<String, dynamic>.from(x as Map)] : [];
  }
  Future<void> decideReopen(int requestId, bool approve, {String? note}) =>
      _api.post('${ApiConfig.misTasks}/reopen-requests/$requestId/decide',
          body: {'approve': approve, if (note != null && note.isNotEmpty) 'note': note});

  /// Partial edit: any of title, description, priority, startDate, startTime,
  /// dueDate, dueTime, estimatedHours. Refused by the server once Done (locked).
  Future<void> updateTask(int id, Map<String, dynamic> fields) =>
      _api.put('${ApiConfig.misTasks}/$id', body: fields);

  Future<void> setTaskStatus(int id, String status) =>
      _api.patch('${ApiConfig.misTasks}/$id/status', body: {'status': status});

  Future<void> commentTask(int id, String text) =>
      _api.post('${ApiConfig.misTasks}/$id/comments', body: {'comment': text});

  // ── team tasks: the creator picks any users, each member does their own part ──
  /// members: [{'userId': 5, 'part': 'Steel check'}]. The task belongs to me; its status
  /// follows the parts (all Done → task Done and locked).
  Future<void> createTeamTask({
    required String title,
    required List<Map<String, dynamic>> members,
    String? description, String priority = 'Scheduled', String? projectCode,
    String? startDate, String? startTime, String? dueDate, String? dueTime,
    double? estimatedHours, List<String> tags = const [],
  }) =>
      _api.post(ApiConfig.misTasks, body: {
        'title': title,
        'isTeam': true,
        'members': members,
        'priority': priority,
        'projectCode': projectCode,
        if (description != null && description.isNotEmpty) 'description': description,
        if (startDate != null) 'startDate': startDate,
        if (startTime != null) 'startTime': startTime,
        if (dueDate != null) 'dueDate': dueDate,
        if (dueTime != null) 'dueTime': dueTime,
        if (estimatedHours != null) 'estimatedHours': estimatedHours,
        if (tags.isNotEmpty) 'tags': tags,
      });

  /// Everyone in the company (team members are not limited to a project).
  Future<List<Map<String, dynamic>>> teamUsers() => taskAssignable(null, purpose: 'team');

  Future<void> addTeamMember(int id, int userId, String? part) =>
      _api.post('${ApiConfig.misTasks}/$id/members', body: {
        'members': [{'userId': userId, 'part': (part == null || part.isEmpty) ? null : part}],
      });
  Future<void> editTeamPart(int id, int memberId, String part) =>
      _api.put('${ApiConfig.misTasks}/$id/members/$memberId', body: {'part': part});
  Future<void> removeTeamMember(int id, int memberId) =>
      _api.delete('${ApiConfig.misTasks}/$id/members/$memberId');
  Future<void> startTeamPart(int id, int memberId) =>
      _api.post('${ApiConfig.misTasks}/$id/members/$memberId/start');
  Future<void> finishTeamPart(int id, int memberId, String note) =>
      _api.post('${ApiConfig.misTasks}/$id/members/$memberId/done', body: {'note': note});
  Future<void> sendBackTeamPart(int id, int memberId, String reason) =>
      _api.post('${ApiConfig.misTasks}/$id/members/$memberId/send-back', body: {'reason': reason});

  // ── follow-ups ──
  Future<List<Map<String, dynamic>>> followups(String scope, {String? boardStatus}) async {
    final d = await _api.get(ApiConfig.misFollowups, projectScoped: false,
        params: {'scope': scope, 'perPage': '200', if (boardStatus != null) 'boardStatus': boardStatus});
    return _items(d);
  }

  Future<Map<String, dynamic>> followupStats() async =>
      _map(await _api.get('${ApiConfig.misFollowups}/stats', projectScoped: false));

  Future<Map<String, dynamic>> followup(int id) async =>
      _map(await _api.get('${ApiConfig.misFollowups}/$id', projectScoped: false));

  Future<List<Map<String, dynamic>>> assignable(String? projectCode) async {
    final d = await _api.get('${ApiConfig.misFollowups}/assignable-users', projectScoped: false,
        params: {if (projectCode != null) 'projectCode': projectCode});
    return d is List ? [for (final x in d) Map<String, dynamic>.from(x as Map)] : [];
  }

  Future<Map<String, dynamic>> act(int id, String action, [Map<String, dynamic> body = const {}]) async =>
      _map(await _api.post('${ApiConfig.misFollowups}/$id/$action', body: body));

  Future<void> commentFollowup(int id, String text) =>
      _api.post('${ApiConfig.misFollowups}/$id/comments', body: {'comment': text});

  // ── Boards (sprints · work items) ──
  /// Open sprints (Active first, then Planned) of a project; 'company' = company-level.
  Future<List<Map<String, dynamic>>> openSprints(String projectCode) async {
    final d = await _api.get(ApiConfig.misSprints, projectScoped: false,
        params: {'projectCode': projectCode, 'status': 'Active,Planned'});
    final list = d is List ? [for (final x in d) Map<String, dynamic>.from(x as Map)] : <Map<String, dynamic>>[];
    list.sort((a, b) => (a['status'] == 'Active' ? 0 : 1).compareTo(b['status'] == 'Active' ? 0 : 1));
    return list;
  }

  /// Sprint backlog as a tree (PBI/Bug → Task), Done items included.
  Future<List<Map<String, dynamic>>> sprintTree(String projectCode, int sprintId) async {
    final d = await _api.get('${ApiConfig.misWorkItems}/tree', projectScoped: false,
        params: {'projectCode': projectCode, 'sprintId': '$sprintId', 'includeDone': '1'});
    final fetched = DateTime.now().millisecondsSinceEpoch;
    return d is List ? [for (final x in d) {...Map<String, dynamic>.from(x as Map), '_fetchedAt': fetched}] : [];
  }

  /// My open Tasks that sit in a sprint (any project) — for the My Work tile.
  Future<int> mySprintTaskCount() async {
    final d = await _api.get(ApiConfig.misWorkItems, projectScoped: false,
        params: {'assignedTo': 'me', 'type': 'Task', 'openOnly': '1', 'limit': '500'});
    return _items(d).where((t) => t['sprintId'] != null).length;
  }

  /// State change with the server's rules (a Task follows the Self Task timer flow).
  Future<void> setWorkItemState(int id, String state) =>
      _api.patch('${ApiConfig.misWorkItems}/$id/state', body: {'state': state});

  Future<void> updateWorkItem(int id, Map<String, dynamic> fields) =>
      _api.put('${ApiConfig.misWorkItems}/$id', body: fields);

  // ── performance ──
  Future<Map<String, dynamic>> myScore({String period = 'month'}) async =>
      _map(await _api.get(ApiConfig.scoreMe, projectScoped: false, params: {'period': period}));

  // ── helpers ──
  static List<Map<String, dynamic>> _items(dynamic d) {
    final list = d is Map ? d['items'] : d;
    return list is List ? [for (final x in list) Map<String, dynamic>.from(x as Map)] : [];
  }

  static Map<String, dynamic> _map(dynamic d) => d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
}
