import 'package:intl/intl.dart';
import 'api_service.dart';

/// Communication API — same endpoints the web ERP uses (erp-frontend/src/lib/commApi.js).
class CommApi {
  CommApi._();
  static const _c = '/comm';
  static ApiService get _api => ApiService.instance;

  static Future<dynamic> _get(String path, [Map<String, String>? params]) =>
      _api.get('$_c$path', params: params, projectScoped: false);

  static List<Map<String, dynamic>> _list(dynamic d, [String? key]) {
    final v = key != null && d is Map ? d[key] : d;
    return v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
  }

  // Conversations & messages
  static Future<List<Map<String, dynamic>>> conversations() async => _list(await _get('/conversations'));
  static Future<int> startDirect(int userId) async {
    final r = await _api.post('$_c/conversations/direct', body: {'userId': userId});
    return (r as Map)['conversationId'] as int;
  }

  /// The newest page, or the one before / after a message, or the one around it.
  static Future<Map<String, dynamic>> messages(int convId, {int? beforeId, int? afterId, int? aroundId}) async {
    final r = await _get('/conversations/$convId/messages', {
      'limit': aroundId == null ? '30' : '20',
      if (beforeId != null) 'beforeId': '$beforeId',
      if (afterId != null) 'afterId': '$afterId',
      if (aroundId != null) 'aroundId': '$aroundId',
    });
    return r is Map ? Map<String, dynamic>.from(r) : {'messages': [], 'hasMore': false};
  }

  /// Messages with these words and in these dates, newest first, 30 at a time.
  static Future<Map<String, dynamic>> searchMessages(int convId, String q, {DateTime? from, DateTime? to, int? beforeId}) async {
    final day = DateFormat('yyyy-MM-dd');
    final r = await _get('/conversations/$convId/search', {
      if (q.isNotEmpty) 'q': q,
      if (from != null) 'from': day.format(from),
      if (to != null) 'to': day.format(to),
      if (beforeId != null) 'beforeId': '$beforeId',
    });
    return r is Map ? Map<String, dynamic>.from(r) : {'messages': [], 'hasMore': false};
  }

  /// [changedWithin] (seconds): also older messages whose attachment was deleted in that time.
  static Future<List<Map<String, dynamic>>> newMessages(int convId, int? afterId, {int? changedWithin}) async =>
      _list(await _get('/conversations/$convId/messages/new',
          afterId != null ? {'afterId': '$afterId', if (changedWithin != null) 'changedWithin': '$changedWithin'} : null));

  /// Removes the file of one's own message for everyone. Gives back the message as it is now.
  static Future<Map<String, dynamic>> deleteAttachment(int messageId) async =>
      Map<String, dynamic>.from(await _api.delete('$_c/messages/$messageId/attachment') as Map);

  /// "Today", "Yesterday", "Fri, 25 Dec", "25 Dec 2025"
  static String dayName(String day) {
    final d = DateTime.tryParse(day);
    if (d == null) return '';
    final n = DateTime.now(), away = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inHours;
    if (away.abs() < 12) return 'Today';
    if (away > 0 && away < 36) return 'Yesterday';
    return DateFormat(d.year == n.year ? 'EEE, d MMM' : 'd MMM yyyy').format(d);
  }

  /// "25 Dec, 3:45 PM"
  static String dayTime(String? sent) {
    final d = DateTime.tryParse(sent ?? '');
    return d == null ? '' : DateFormat('d MMM, h:mm a').format(d);
  }

  /// Returns true when there was no internet and the message was queued
  /// (it is sent automatically once back online).
  static Future<bool> sendMessage(int convId, String text, {int? replyTo}) async {
    final r = await _api.post('$_c/conversations/$convId/messages',
        body: {'content': text, 'type': 'text', if (replyTo != null) 'replyToId': replyTo}, queueOffline: true, label: 'Message', tag: 'chat:$convId');
    return r is Map && r['queued'] == true;
  }

  /// Gives back the address the file now has.
  static Future<String?> sendFile(int convId, String path, String name, String caption, void Function(double) onProgress, {int? replyTo}) async {
    final r = await _api.uploadFiles('$_c/conversations/$convId/media',
          fields: {if (caption.isNotEmpty) 'caption': caption, if (replyTo != null) 'replyToId': '$replyTo'}, files: [('file', path)], names: {path: name},
          timeout: const Duration(minutes: 8), onProgress: onProgress);
    return r is Map ? r['fileUrl'] as String? : null;
  }

  /// Sends a message, or its file, on to other people. How many got it.
  static Future<int> forward(int messageId, List<int> userIds) async {
    final r = await _api.post('$_c/messages/$messageId/forward', body: {'userIds': userIds});
    final sent = r is Map ? r['sent'] : null;
    return sent is num ? sent.toInt() : sent is List ? sent.length : userIds.length;
  }

  static Future<void> setTyping(int convId) => _api.post('$_c/conversations/$convId/typing');

  /// Names of those writing in this chat right now.
  static Future<List<String>> typing(int convId) async => [for (final t in _list(await _get('/conversations/$convId/typing'))) '${t['userName'] ?? ''}'];

  static Future<void> mute(int convId, bool on) => _api.post('$_c/conversations/$convId/mute', body: {'mute': on});

  static Future<Map<String, dynamic>> conversation(int convId) async {
    final r = await _get('/conversations/$convId');
    return r is Map ? Map<String, dynamic>.from(r) : {};
  }

  // Groups
  static Future<int> createGroup(String name, List<int> memberIds, {String? description}) async {
    final r = await _api.post('$_c/conversations/group', body: {
      'name': name,
      'memberIds': memberIds,
      if ((description ?? '').isNotEmpty) 'description': description,
    });
    return (r as Map)['conversationId'] as int;
  }

  static Future<void> inviteToGroup(int convId, List<int> userIds) =>
      _api.post('$_c/conversations/$convId/invite', body: {'userIds': userIds});
  static Future<void> removeMember(int convId, int userId) => _api.delete('$_c/conversations/$convId/members/$userId');
  static Future<void> promoteMember(int convId, int userId) =>
      _api.post('$_c/conversations/$convId/members/$userId/promote');
  static Future<void> updateGroupInfo(int convId, {String? name, String? description}) => _api.patch(
      '$_c/conversations/$convId/info',
      body: {if (name != null) 'name': name, if (description != null) 'description': description});
  static Future<void> leaveConversation(int convId) => _api.post('$_c/conversations/$convId/leave');
  static Future<List<Map<String, dynamic>>> invites() async => _list(await _get('/invites'));
  static Future<void> respondInvite(int convId, bool accept) =>
      _api.post('$_c/invites/$convId/${accept ? 'accept' : 'decline'}');

  // Calls (WebRTC signalling over REST, same protocol as the web CallPopup)
  static Future<int> startCall(List<int> participantIds, {bool video = false}) async {
    final r = await _api.post('$_c/calls', body: {'participantIds': participantIds, 'callType': video ? 'video' : 'voice'});
    return (r as Map)['callId'] as int;
  }

  static Future<void> answerCall(int id) => _api.post('$_c/calls/$id/answer');
  static Future<void> leaveCall(int id) => _api.post('$_c/calls/$id/leave');
  static Future<void> inviteToCall(int id, List<int> userIds) => _api.post('$_c/calls/$id/invite', body: {'userIds': userIds});
  static Future<Map<String, dynamic>?> callDetail(int id) async {
    final r = await _get('/calls/$id');
    return r is Map && r.isNotEmpty ? Map<String, dynamic>.from(r) : null;
  }

  static Future<List<Map<String, dynamic>>> incomingCalls() async => _list(await _get('/calls/incoming'));
  static Future<List<Map<String, dynamic>>> callHistory() async => _list(await _get('/calls/history'));
  static Future<void> sendSignal(int callId, int receiverId, String type, [Map<String, dynamic>? payload]) =>
      _api.post('$_c/calls/$callId/signal', body: {'receiverId': receiverId, 'signalType': type, 'payload': payload ?? {}});
  static Future<List<Map<String, dynamic>>> pollSignals(int callId) async => _list(await _get('/calls/$callId/signals'));
  static Future<List<Map<String, dynamic>>> turnServers() async {
    try {
      return _list(await _get('/turn-credentials'), 'iceServers');
    } catch (_) {
      return [];
    }
  }

  /// "I'm here" for online status in chat. [background]: app minimised or
  /// closed but still reachable by push (the server keeps it online longer).
  static Future<void> heartbeat({bool background = false}) =>
      _api.post('$_c/heartbeat', body: {'source': background ? 'app_bg' : 'app'});

  // People
  static Future<List<Map<String, dynamic>>> directory([String? search]) async =>
      _list(await _get('/directory', (search ?? '').isEmpty ? null : {'search': search!}));

  // Pings
  static const pingTypes = {
    'ping': 'Ping',
    'nudge': 'Nudge',
    'attention': 'Attention Required',
    'approval_request': 'Approval Requested',
    'urgent': 'URGENT',
    'review': 'Need Review',
    'check': 'Please Check',
  };
  static Future<List<Map<String, dynamic>>> receivedPings() async => _list(await _get('/pings/received'));
  static Future<List<Map<String, dynamic>>> sentPings() async => _list(await _get('/pings/sent'));
  static Future<int> unreadPingCount() async {
    final r = await _get('/pings/unread-count');
    return r is Map ? (r['count'] as num? ?? 0).toInt() : 0;
  }

  /// Returns true when queued offline.
  static Future<bool> sendPing(int receiverId, String type, String? message) async {
    final r = await _api.post('$_c/pings',
        body: {'receiverId': receiverId, 'pingType': type, if ((message ?? '').isNotEmpty) 'message': message},
        queueOffline: true, label: pingTypes[type] ?? 'Ping', tag: 'ping');
    return r is Map && r['queued'] == true;
  }
  static Future<void> markPingRead(int id) => _api.post('$_c/pings/$id/read');
  static Future<void> markAllPingsRead() => _api.post('$_c/pings/read-all');

  // Notifications
  static Future<Map<String, dynamic>> notifications({bool unreadOnly = false}) async {
    final r = await _get('/notifications', unreadOnly ? {'unreadOnly': 'true'} : {'limit': '100'});
    return r is Map ? Map<String, dynamic>.from(r) : {'items': [], 'unreadCount': 0};
  }

  /// One page of alerts (this endpoint counts with limit / offset).
  static Future<PageData> notificationsPage(int page, int limit) async {
    final r = await _get('/notifications', {'limit': '$limit', 'offset': '${(page - 1) * limit}'});
    final m = r is Map ? r : const {};
    final total = (m['total'] as num?)?.toInt() ?? 0;
    return PageData(m['items'] ?? const [], total: total, hasNext: page * limit < total);
  }

  static List<Map<String, dynamic>> items(Map<String, dynamic> n) => _list(n, 'items');
  static Future<void> markNotificationRead(int id) => _api.post('$_c/notifications/$id/read');
  static Future<void> markAllNotificationsRead() => _api.post('$_c/notifications/read-all');

  // Announcements
  static Future<List<Map<String, dynamic>>> announcements() async => _list(await _get('/announcements'));
  static Future<void> markAnnouncementRead(int id) => _api.post('$_c/announcements/$id/read');

  /// "2026-11-07 10:05:00" → "10:05" today, otherwise "07 Nov".
  /// "14:05" part of a server time → "2:05 PM". Chat times arrive in the
  /// office's own time and are shown as sent, like the web does.
  static String clock(String s) {
    if (s.length < 16) return '';
    final h = int.tryParse(s.substring(11, 13)) ?? 0;
    return '${h % 12 == 0 ? 12 : h % 12}:${s.substring(14, 16)} ${h < 12 ? 'AM' : 'PM'}';
  }

  static String shortTime(String? s) {
    if (s == null || s.length < 16) return '';
    final now = DateTime.now();
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    if (s.startsWith(today)) return clock(s);
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final m = int.tryParse(s.substring(5, 7)) ?? 1;
    return '${s.substring(8, 10)} ${months[(m - 1).clamp(0, 11)]}';
  }
}
