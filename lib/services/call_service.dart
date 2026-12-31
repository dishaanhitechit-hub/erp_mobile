import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'api_service.dart';
import 'comm_api.dart';
import 'push_service.dart';
import '../screens/comm/call_screen.dart';

/// Lets the ringing / in-call screens show over the lock screen (and wake the
/// screen) like a phone call. On only while one of them is open, so the ERP is
/// never visible on a locked phone otherwise.
class CallLockScreen {
  static const _ch = MethodChannel('erp/call_screen');
  static int _open = 0;

  static void enter() {
    if (_open++ == 0) _set(true);
  }

  static void leave() {
    if (_open > 0 && --_open == 0) _set(false);
  }

  static void _set(bool on) => _ch.invokeMethod('ringing', on).catchError((_) {});

  /// Android takes the microphone away from an app that is not on screen,
  /// unless it shows that a call is going on. Call once the microphone is on.
  static void talking(String name, {required bool video}) => _ch.invokeMethod('talking', {'name': name, 'video': video}).catchError((_) {});
  static void silent() => _ch.invokeMethod('silent').catchError((_) {});
}

/// Global navigator so a ringing call can open from anywhere in the app.
final appNavigatorKey = GlobalKey<NavigatorState>();

/// Watches for incoming calls (from the web ERP or other phones) and opens
/// the ringing screen. Only one call at a time.
class CallService {
  CallService._();
  static final instance = CallService._();

  Timer? _timer;
  bool _checking = false;

  /// Call currently shown (ringing or in progress).
  int? activeCallId;
  final _dismissed = <int>{}; // declined / already handled
  int? _talking; // the call whose screen is open

  /// The call to answer without asking again: "Answer" was tapped in the tray.
  final answerNow = ValueNotifier<int?>(null);

  final _rung = <int, Map<String, dynamic>>{}; // ringing in the tray while the app is minimised

  static Future<bool> answeredElsewhere(int id) async {
    final d = await CommApi.callDetail(id);
    final me = ApiService.instance.userId;
    final mine = (d?['participants'] as List? ?? []).whereType<Map>().where((p) => p['userId'] == me).firstOrNull?['state'];
    return const {'in_call', 'away', 'left', 'declined'}.contains(mine);
  }

  /// Told by the call screen. The ringing page is replaced by it, so only this
  /// says how long the phone is really busy.
  void callOpened(int id) => activeCallId = _talking = id;
  void callClosed(int id) {
    _dismissed.add(id);
    if (_talking == id) _talking = null;
    if (activeCallId == id) activeCallId = null;
  }

  void start() {
    _timer?.cancel();
    _checking = false; // Android cuts the network of a minimised app: a question asked then may still hang
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => checkIncoming());
    checkIncoming();
  }

  /// Minimised: a call still rings, but the phone is asked less often, and not
  /// at all when pushes do it.
  void setForeground(bool front) {
    if (_timer == null && !front) return;
    _timer?.cancel();
    if (front) return start();
    _timer = PushService.active ? null : Timer.periodic(const Duration(seconds: 8), (_) => checkIncoming());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    activeCallId = _talking = null;
    answerNow.value = null;
    _dismissed.clear();
    _rung.clear();
  }

  Future<void> checkIncoming() async {
    if (_checking || activeCallId != null || ApiService.instance.userId == null) return;
    _checking = true;
    try {
      final calls = await CommApi.incomingCalls();
      final waiting = [for (final c in calls) if (!_dismissed.contains(c['callId'])) c];
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        _rung.clear(); // the ringing page takes over, sound included
        if (waiting.isNotEmpty && activeCallId == null) _showIncoming(waiting.first);
        return;
      }
      // Android draws no page of an app that is not on screen, so nothing on
      // that page could make a sound: ring from here
      for (final c in waiting) {
        if (_rung.containsKey(c['callId'])) continue;
        _rung[c['callId'] as int] = c;
        await ring(c);
      }
      for (final id in _rung.keys.toList()) {
        if (waiting.any((c) => c['callId'] == id)) continue;
        final c = _rung.remove(id)!;
        await answeredElsewhere(id) ? await cancelRingNotification(id) : await missed(c);
      }
    } catch (e) {
      debugPrint('[call] incoming calls: $e');
    } finally {
      _checking = false;
    }
  }

  void _showIncoming(Map<String, dynamic> call) {
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    final id = call['callId'] as int;
    activeCallId = id;
    nav.push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => IncomingCallScreen(call: call))).whenComplete(() {
      _dismissed.add(id);
      if (activeCallId == id && _talking != id) activeCallId = null;
    });
  }

  /// Start a call to these people and open the call screen.
  bool _starting = false; // a second tap while the server is asked must not ring twice

  Future<void> startCall(BuildContext context, List<Map<String, dynamic>> people, {required bool video}) async {
    if (_starting) return;
    final me = ApiService.instance.userId;
    final ids = people.map((p) => (p['userId'] as num).toInt()).where((id) => id != me).toSet().toList();
    if (ids.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No one else to call')));
      return;
    }
    if (activeCallId != null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You are already in a call')));
      return;
    }
    final nav = Navigator.of(context);
    _starting = true;
    try {
      final callId = await CommApi.startCall(ids, video: video);
      activeCallId = callId;
      _starting = false;
      final names = {for (final p in people) (p['userId'] as num).toInt(): '${p['userName'] ?? ''}'};
      await nav.push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CallScreen(callId: callId, video: video, names: names, outgoing: true),
      ));
      callClosed(callId);
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      _starting = false;
    }
  }

  // ── Ringing notification (app in background / closed) ──────────────────

  static final _ringChannel = AndroidNotificationDetails(
    'erp_calls',
    'Incoming calls',
    channelDescription: 'Voice and video calls from Edox',
    importance: Importance.max,
    priority: Priority.max,
    category: AndroidNotificationCategory.call,
    fullScreenIntent: true, // ring over the lock screen like a phone call
    timeoutAfter: 45000,
    ongoing: true,
    autoCancel: true,
    playSound: true,
    sound: const UriAndroidNotificationSound('content://settings/system/ringtone'),
    audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
    additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: keep ringing until answered / timeout
    actions: const [
      AndroidNotificationAction(declineAction, 'Decline', titleColor: Color(0xFFD63A3A)),
      AndroidNotificationAction(answerAction, 'Answer', titleColor: Color(0xFF1F9254), showsUserInterface: true),
    ],
  );
  static const answerAction = 'call_answer', declineAction = 'call_decline';

  static int? callOf(String? payload) => payload != null && payload.startsWith('call:') ? int.tryParse(payload.substring(5)) : null;

  /// The ringing notification, or "Answer" on it, was tapped.
  void openedFromTray(int id, {required bool answer}) {
    if (answer) answerNow.value = id;
    checkIncoming();
  }

  /// Is this call still waiting for this user? Asking for the incoming calls
  /// also lets the server close those that rang too long.
  static Future<bool> stillRinging(int id) async {
    if ((await CommApi.incomingCalls()).any((c) => c['callId'] == id)) return true;
    final d = await CommApi.callDetail(id);
    if (d == null || !['ringing', 'active'].contains(d['status'])) return false;
    final me = ApiService.instance.userId;
    return (d['participants'] as List? ?? []).whereType<Map>().any((p) => p['userId'] == me && p['state'] == 'ringing');
  }

  /// App closed: stops the ringing when the caller hangs up or it is answered
  /// elsewhere. Android gives a push about half a minute.
  static Future<void> watchRinging(FlutterLocalNotificationsPlugin plugin) async {
    var calls = await CommApi.incomingCalls();
    final until = DateTime.now().add(const Duration(seconds: 24));
    while (calls.isNotEmpty && DateTime.now().isBefore(until)) {
      await Future<void>.delayed(const Duration(seconds: 3));
      try {
        final now = await CommApi.incomingCalls();
        for (final c in calls) {
          if (!now.any((n) => n['callId'] == c['callId'])) await plugin.cancel(id: _ringId(c['callId'] as int));
        }
        calls = now;
      } catch (_) {}
    }
  }

  /// Stays in the tray after a call nobody took.
  static Future<void> missed(Map<String, dynamic> c) async {
    try {
      await FlutterLocalNotificationsPlugin().show(
        id: _ringId(c['callId'] as int),
        title: 'Missed call from ${c['initiatorName'] ?? 'someone'}',
        body: c['callType'] == 'video' ? 'Video call' : 'Voice call',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('erp_comm', 'Messages & pings', channelDescription: 'Chat messages and pings from Edox', importance: Importance.high, priority: Priority.high, category: AndroidNotificationCategory.missedCall),
        ),
        payload: '{"type":"incoming_call","data":{},"at":"${c['callId']}"}', // opens the list of calls
      );
    } catch (_) {}
  }

  static int _ringId(int callId) => 300000 + callId;

  /// Show a ringing notification for each incoming call (background check).
  static Future<void> ringIncoming(FlutterLocalNotificationsPlugin plugin) async {
    for (final c in await CommApi.incomingCalls()) {
      await ring(c, plugin);
    }
  }

  /// Ringtone + heads-up notification for one call.
  static Future<void> ring(Map<String, dynamic> c, [FlutterLocalNotificationsPlugin? plugin]) async {
    final id = c['callId'] as int;
    final video = c['callType'] == 'video';
    try {
      await (plugin ?? FlutterLocalNotificationsPlugin()).show(
        id: _ringId(id),
        title: '${c['initiatorName'] ?? 'Someone'} is calling',
        body: video ? 'Incoming video call' : 'Incoming voice call',
        notificationDetails: NotificationDetails(android: _ringChannel),
        payload: 'call:$id',
      );
    } catch (e) {
      debugPrint('[call] could not ring: $e');
    }
  }

  static Future<void> cancelRingNotification(int callId) async {
    try {
      await FlutterLocalNotificationsPlugin().cancel(id: _ringId(callId));
    } catch (_) {}
  }
}

/// "Decline" on the ringing notification: runs without opening the app.
@pragma('vm:entry-point')
Future<void> onTrayAction(NotificationResponse r) async {
  final id = CallService.callOf(r.payload);
  if (id == null || r.actionId != CallService.declineAction) return;
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (await ApiService.instance.isLoggedIn()) await CommApi.leaveCall(id);
  } catch (_) {}
}
