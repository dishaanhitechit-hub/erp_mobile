import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'api_service.dart';
import 'call_service.dart';
import 'comm_api.dart';
import 'dpr_queue.dart';
import 'offline_store.dart';
import 'offline_sync.dart';
import 'push_service.dart';

/// Unread counts for the Communication tab + phone notifications for new
/// pings, alerts and chat messages coming from the web ERP or other phones.
///
///  • App open / in background: checks every [_interval].
///  • App closed: Android WorkManager checks about every 15 minutes
///    (the shortest interval Android allows). Instant delivery to a closed
///    app needs Firebase push (FCM) on the backend.
class CommNotifier extends ChangeNotifier {
  CommNotifier._();
  static final instance = CommNotifier._();

  static const _interval = Duration(seconds: 15);
  static const _bgTask = 'erp-comm-check';
  static const _seenKey = 'comm_seen_v1';

  final _plugin = FlutterLocalNotificationsPlugin();
  Timer? _timer;
  Timer? _heartbeat;
  bool _ready = false;

  int unreadPings = 0;
  int unreadAlerts = 0;
  int unreadChats = 0;
  int get total => unreadPings + unreadAlerts + unreadChats;

  /// Set when the user taps a phone notification: what it was about
  /// (see NotifTarget). The shell opens it and sets this back to null.
  final tapped = ValueNotifier<Map<String, dynamic>?>(null);

  /// Tab of the Communication screen to show; the shell brings it to front.
  final commTab = ValueNotifier<int?>(null);
  void showTab(int tab) {
    commTab.value = null; // the same tab may be asked for twice
    commTab.value = tab;
  }

  static const _handledKey = 'notif_opened';

  /// Android can report one tap twice (as the launch and as a tap), and hands
  /// out the same launch again when the app is reopened from the recent apps:
  /// each notification is opened once.
  Future<void> _onTap(NotificationResponse? r) async {
    final payload = r?.payload;
    if (payload == null) return;
    if (CallService.callOf(payload) case final id?) return CallService.instance.openedFromTray(id, answer: r!.actionId == CallService.answerAction);
    if (payload == _opened) return;
    _opened = payload;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_handledKey) == payload) return;
      await prefs.setString(_handledKey, payload);
    } catch (_) {}
    try {
      tapped.value = Map<String, dynamic>.from(jsonDecode(payload) as Map);
    } catch (_) {
      showTab(0);
    }
  }

  String? _opened;

  /// Takes a notification out of the tray once its subject is on screen.
  Future<void> dismiss({int? chat, int? alert}) async {
    try {
      if (chat != null) await _plugin.cancel(id: _chatId(chat));
      if (alert != null) await _plugin.cancel(id: _alertId(alert));
    } catch (_) {}
  }

  static int _alertId(int id) => 100000 + id;
  static int _chatId(int id) => 200000000 + id;

  // ── Setup ────────────────────────────────────────────────────────────────

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    _ready = true;
    await initPlugin(_plugin, onTap: _onTap);
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) _onTap(launch!.notificationResponse);
    try {
      await Workmanager().initialize(commBackgroundDispatcher);
    } catch (_) {/* not supported on this platform */}
  }

  /// Single-colour status-bar icon (res/drawable/ic_stat_erp.xml).
  static const icon = 'ic_stat_erp';

  static Future<void> initPlugin(FlutterLocalNotificationsPlugin p,
      {void Function(NotificationResponse)? onTap}) async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings(icon),
      iOS: DarwinInitializationSettings(),
    );
    await p.initialize(settings: settings, onDidReceiveNotificationResponse: onTap, onDidReceiveBackgroundNotificationResponse: onTrayAction);
  }

  /// Call after login (and on app start when already logged in).
  Future<void> start() async {
    if (kIsWeb) return;
    await init();
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    try {
      await Workmanager().registerPeriodicTask(
        _bgTask,
        _bgTask,
        frequency: const Duration(minutes: 15),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } catch (_) {}
    _running = true;
    _schedule(front: true);
    unawaited(sendHeartbeat());
    await check(); // seeds "already seen" before any push can arrive
    CallService.instance.start(); // ringing screen for incoming calls
    unawaited(PushService.start()); // instant push when Firebase is configured
  }

  bool _running = false;

  /// App on screen: check often. Minimised: only once a minute, and not at all
  /// when pushes reach this phone, so the battery is left alone.
  void _schedule({required bool front}) {
    _timer?.cancel();
    _heartbeat?.cancel();
    if (front) {
      _timer = Timer.periodic(_interval, (_) => check());
      // Online status in chat: check in every 45 s while the app is on screen.
      _heartbeat = Timer.periodic(const Duration(seconds: 45), (_) => sendHeartbeat());
    } else if (!PushService.active) {
      _timer = Timer.periodic(const Duration(minutes: 1), (_) => check());
    }
  }

  void setForeground(bool front) {
    if (!_running) return;
    _schedule(front: front);
    CallService.instance.setForeground(front);
    if (front) unawaited(check());
  }

  /// Call on logout while the login token is still valid.
  Future<void> stop() async {
    _running = false;
    tapped.value = null;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
    CallService.instance.stop();
    await PushService.stop();
    _timer?.cancel();
    _timer = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    unreadPings = unreadAlerts = unreadChats = 0;
    notifyListeners();
    try {
      await Workmanager().cancelByUniqueName(_bgTask);
    } catch (_) {}
  }

  // ── Online status ────────────────────────────────────────────────────────

  /// Check in for online status: "app" while it's on screen, "app_bg" when it
  /// is minimised (others then keep seeing you online for ~20 minutes, renewed
  /// by the background job and by pushes).
  Future<void> sendHeartbeat() async {
    if (ApiService.instance.userId == null) return;
    final state = WidgetsBinding.instance.lifecycleState;
    final background = state != null && state != AppLifecycleState.resumed;
    try {
      await CommApi.heartbeat(background: background);
    } catch (_) {}
  }

  // ── Checking ─────────────────────────────────────────────────────────────

  /// Refresh counts and show a phone notification for anything new.
  Future<void> check() async {
    if (ApiService.instance.userId == null) return;
    try {
      final r = await runCheck(_plugin);
      if (r.pings == unreadPings && r.alerts == unreadAlerts && r.chats == unreadChats) return;
      unreadPings = r.pings;
      unreadAlerts = r.alerts;
      unreadChats = r.chats;
      notifyListeners();
    } on ApiException catch (e) {
      if (e.code == 401) _timer?.cancel();
    } catch (_) {}
  }

  /// Shared by the foreground timer and the background task.
  /// [ringCalls]: also show a ringing notification for incoming calls (app in
  /// background / closed — in the foreground the call screen opens instead).
  static Future<({int pings, int alerts, int chats})> runCheck(FlutterLocalNotificationsPlugin plugin,
      {bool ringCalls = false}) async {
    if (ringCalls) {
      try {
        await CallService.ringIncoming(plugin);
      } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final seen = _Seen.load(prefs.getString(_seenKey));
    final firstRun = seen.isEmpty;

    final results = await Future.wait([
      CommApi.notifications(unreadOnly: true),
      CommApi.unreadPingCount(),
      CommApi.conversations(),
    ]);
    final notifs = results[0] as Map<String, dynamic>;
    final pings = results[1] as int;
    final convs = results[2] as List<Map<String, dynamic>>;

    final toShow = <(int, String, String, NotificationDetails, Map<String, dynamic>)>[];

    // Alerts (pings create one of these on the backend, so a ping shows here too)
    for (final n in CommApi.items(notifs)) {
      final id = n['id'];
      if (id is! int || seen.alerts.contains(id)) continue;
      seen.alerts.add(id);
      if (n['type'] == 'incoming_call') continue; // calls ring separately (see CallService)
      // the task app tells about these itself; here they are only in Alerts
      if (isTask('${n['type'] ?? ''}')) continue;
      final title = '${n['title'] ?? 'Notification'}', body = '${n['body'] ?? ''}', type = '${n['type'] ?? ''}';
      toShow.add((_alertId(id), title, body, detailsFor(type, body), {'type': type, 'data': n['data'] is Map ? n['data'] : const {}, 'alertId': id}));
    }

    // Chat messages (messages don't create alerts, so watch unread chats)
    var chats = 0;
    for (final c in convs) {
      final unread = (c['unreadCount'] as num? ?? 0).toInt();
      chats += unread;
      final last = c['lastMessage'];
      final key = '${c['conversationId']}';
      final stamp = last is Map ? '${last['sentAt']}' : '';
      if (unread == 0 || c['isMuted'] == true || seen.chats[key] == stamp) {
        if (unread == 0) seen.chats[key] = stamp;
        continue;
      }
      seen.chats[key] = stamp;
      final from = last is Map ? '${last['senderName'] ?? c['name']}' : '${c['name']}';
      final text = last is Map ? '${last['content'] ?? 'Sent an attachment'}' : 'New message';
      final title = c['type'] == 'direct' ? from : '${c['name']} • $from';
      final id = c['conversationId'] as int;
      final me = '${ApiService.instance.currentUser?['id']}';
      toShow.add((
        _chatId(id), title, unread > 1 ? '$text  (+${unread - 1} more)' : text,
        _chatDetails(from: from, text: text, group: c['type'] == 'direct' ? null : '${c['name']}', me: me, unread: unread),
        {'type': 'chat', 'data': {'conversationId': id, 'title': c['name'] ?? from}, 'at': stamp}, // the time makes each one distinct
      ));
    }

    seen.trim();
    await prefs.setString(_seenKey, seen.encode());

    // First run after install/login: remember what is already there, don't spam.
    if (!firstRun) {
      for (final (id, title, body, details, payload) in toShow.take(5)) {
        await plugin.show(
          id: id,
          title: title,
          body: body,
          notificationDetails: details,
          payload: jsonEncode(payload),
        );
      }
    }
    return (pings: pings, alerts: (notifs['unreadCount'] as num? ?? 0).toInt(), chats: chats);
  }

  static NotificationDetails _details(String channel, String name, String about, {StyleInformation? style, AndroidNotificationCategory? category, int? number}) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          channel, name,
          channelDescription: about,
          importance: Importance.high,
          priority: Priority.high,
          icon: icon,
          color: const Color(0xFF123A6B),
          styleInformation: style,
          category: category,
          number: number,
        ),
        iOS: DarwinNotificationDetails(threadIdentifier: channel),
      );

  /// Each kind has its own channel, so people can silence one and keep the
  /// others in the phone's settings. Long texts open up in the tray.
  static NotificationDetails detailsFor(String type, String body) {
    final style = body.length > 40 || body.contains('\n') ? BigTextStyleInformation(body) : null;
    if (isTask(type) || type == 'meeting_invite') {
      return _details('erp_tasks', 'Tasks & reminders', 'Your tasks, follow-ups, calendar and call reminders', style: style, category: AndroidNotificationCategory.reminder);
    }
    if (type == 'ping' || type == 'chat_invite' || type == 'message') return _details('erp_comm', 'Messages & pings', 'Chat messages and pings from Edox', style: style);
    return _details('erp_alerts', 'Alerts & approvals', 'Approvals, site reports, assets, HR and notices', style: style);
  }

  /// Shown by Android as a conversation, with the sender's name.
  static NotificationDetails _chatDetails({required String from, required String text, String? group, required String me, required int unread}) => _details(
        'erp_comm', 'Messages & pings', 'Chat messages and pings from Edox',
        category: AndroidNotificationCategory.message,
        number: unread,
        style: MessagingStyleInformation(
          Person(name: 'You', key: me),
          conversationTitle: group,
          groupConversation: group != null,
          messages: [Message(text, DateTime.now(), Person(name: from))],
        ),
      );

  static bool isTask(String type) => type.startsWith('mis_') || type == 'connect_todo_reminder';

  static Future<void> clearSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_seenKey);
  }
}

/// Ids already notified about (stored so foreground + background agree).
class _Seen {
  final Set<int> alerts;
  final Map<String, String> chats;
  _Seen(this.alerts, this.chats);

  bool get isEmpty => alerts.isEmpty && chats.isEmpty;

  static _Seen load(String? raw) {
    try {
      final m = jsonDecode(raw ?? '') as Map<String, dynamic>;
      return _Seen(
        {for (final v in (m['a'] as List? ?? [])) if (v is int) v},
        Map<String, String>.from(m['c'] as Map? ?? {}),
      );
    } catch (_) {
      return _Seen({}, {});
    }
  }

  void trim() {
    if (alerts.length > 500) {
      final keep = (alerts.toList()..sort()).sublist(alerts.length - 300);
      alerts
        ..clear()
        ..addAll(keep);
    }
  }

  String encode() => jsonEncode({'a': alerts.toList(), 'c': chats});
}

/// Runs in a background isolate (WorkManager) while the app is closed.
@pragma('vm:entry-point')
void commBackgroundDispatcher() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      if (!await ApiService.instance.isLoggedIn()) return true;
      final plugin = FlutterLocalNotificationsPlugin();
      await CommNotifier.initPlugin(plugin);
      await CommNotifier.runCheck(plugin, ringCalls: true);
    } catch (_) {}
    await backgroundRefresh();
    return true;
  });
}

/// Work done while the app is closed (background job about every 15 min, and
/// whenever a push wakes the app): stay "online" in chat, send anything that
/// was saved offline, and keep the offline copy fresh. Each step on its own.
Future<void> backgroundRefresh() async {
  try {
    if (!await ApiService.instance.isLoggedIn()) return;
  } catch (_) {
    return;
  }
  Future<void> step(Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {}
  }

  await step(() => CommApi.heartbeat(background: true));
  await step(() => Outbox.instance.flush()); // chat messages / pings typed offline
  await step(() => DprQueue.instance.flush()); // site photos taken offline
  await step(() => OfflineSync.instance.autoSync()); // saved data (every 6 h; details on Wi-Fi)
}
