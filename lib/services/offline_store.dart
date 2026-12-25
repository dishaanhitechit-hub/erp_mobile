import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'json_worker.dart';

/// A saved server response.
class CachedEntry {
  final DateTime savedAt;
  final dynamic data;
  CachedEntry(this.savedAt, this.data);
}

/// On-device copy of every GET response, so screens open without internet.
/// One small JSON file per request (path + query), under the app's private
/// support folder. Cleared on logout.
class OfflineStore {
  OfflineStore._();
  static final instance = OfflineStore._();

  Directory? _dir;
  final _mem = <String, CachedEntry>{}; // recently used, avoids disk reads

  Future<Directory?> _folder() async {
    if (_dir != null) return _dir;
    if (kIsWeb) return null;
    try {
      final base = await getApplicationSupportDirectory();
      _dir = Directory('${base.path}/offline');
      await _dir!.create(recursive: true);
    } catch (_) {
      _dir = null;
    }
    return _dir;
  }

  /// FNV-1a hash → safe, short file name.
  static String _name(String key) {
    var h = 0xcbf29ce484222325;
    for (final c in utf8.encode(key)) {
      h ^= c;
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return '${h.toRadixString(16)}.json';
  }

  Future<void> put(String key, dynamic data) async {
    final entry = CachedEntry(DateTime.now(), data);
    _remember(key, entry);
    final dir = await _folder();
    if (dir == null) return;
    try {
      final tmp = File('${dir.path}/${_name(key)}.tmp');
      final doc = {'k': key, 't': entry.savedAt.millisecondsSinceEpoch, 'd': data};
      await tmp.writeAsString(jsonEncode(doc));
      await tmp.rename('${dir.path}/${_name(key)}');
    } catch (_) {}
  }

  /// Keeps the server's answer exactly as it came: nothing is packed again, the
  /// bytes only go to the file. [data] is what the app made of it; [page] when
  /// that includes the paging.
  Future<void> putRaw(String key, Uint8List raw, dynamic data, {bool page = false}) async {
    final now = DateTime.now();
    _mem.remove(key);
    if (raw.length < 256 * 1024) _remember(key, CachedEntry(now, data)); // big lists stay on disk only
    final dir = await _folder();
    if (dir == null) return;
    try {
      final tmp = File('${dir.path}/${_name(key)}.tmp'), out = tmp.openWrite();
      out.write('{"k":${jsonEncode(key)},"t":${now.millisecondsSinceEpoch},"p":$page,"w":');
      out.add(raw);
      out.write('}');
      await out.close();
      await tmp.rename('${dir.path}/${_name(key)}');
    } catch (_) {}
  }

  void _remember(String key, CachedEntry e) {
    _mem[key] = e;
    if (_mem.length > 60) _mem.remove(_mem.keys.first);
  }

  Future<CachedEntry?> get(String key) async {
    final m = _mem[key];
    if (m != null) return m;
    final dir = await _folder();
    if (dir == null) return null;
    try {
      final f = File('${dir.path}/${_name(key)}');
      if (!await f.exists()) return null;
      final j = await JsonWorker.decode(await f.readAsBytes());
      if (j is! Map || j['k'] != key) return null;
      final w = j['w'];
      final data = !j.containsKey('w') ? j['d'] : j['p'] == true ? w : w is Map && w.containsKey('data') ? w['data'] : w;
      final e = CachedEntry(DateTime.fromMillisecondsSinceEpoch(j['t'] as int), data);
      _remember(key, e);
      return e;
    } catch (_) {
      return null;
    }
  }

  /// Drops copies nobody refreshed for [maxAge], then the oldest ones until
  /// the rest fits in [maxBytes].
  Future<void> prune({Duration maxAge = const Duration(days: 60), int maxBytes = 150 << 20}) async {
    final dir = await _folder();
    if (dir == null) return;
    try {
      final files = <(File, DateTime, int)>[];
      await for (final f in dir.list()) {
        if (f is! File) continue;
        final s = await f.stat();
        files.add((f, s.modified, s.size));
      }
      files.sort((a, b) => b.$2.compareTo(a.$2)); // newest first
      final cut = DateTime.now().subtract(maxAge);
      var kept = 0;
      for (final (f, at, size) in files) {
        kept += size;
        if (at.isBefore(cut) || kept > maxBytes) await f.delete();
      }
    } catch (_) {}
  }

  /// Number of saved responses and their size on disk.
  Future<(int, int)> stats() async {
    final dir = await _folder();
    if (dir == null) return (0, 0);
    var n = 0, bytes = 0;
    try {
      await for (final f in dir.list()) {
        if (f is File && f.path.endsWith('.json')) {
          n++;
          bytes += await f.length();
        }
      }
    } catch (_) {}
    return (n, bytes);
  }

  Future<void> clear() async {
    _mem.clear();
    final dir = await _folder();
    try {
      if (dir != null && await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    _dir = null;
  }
}

/// Something the user did offline (chat message, ping) waiting to be sent.
class OutboxItem {
  final String id, method, path, label;
  final Map<String, dynamic> body;

  /// Groups items for a screen, e.g. `chat:12` → pending bubbles in that chat.
  final String? tag;
  final DateTime createdAt;

  /// Set when the server refused this item (bad data, no permission, record
  /// gone…). The item is KEPT until the user retries or deletes it — it is
  /// never thrown away silently.
  String? failedReason;
  DateTime? failedAt;

  /// Sending attempts that hit a server error (for information).
  int attempts;

  OutboxItem({
    required this.id,
    required this.method,
    required this.path,
    required this.label,
    required this.body,
    this.tag,
    required this.createdAt,
    this.failedReason,
    this.failedAt,
    this.attempts = 0,
  });

  bool get failed => failedReason != null;

  Map<String, dynamic> toJson() => {
        'id': id, 'method': method, 'path': path, 'label': label, 'body': body, 'tag': tag,
        't': createdAt.millisecondsSinceEpoch,
        'failed': failedReason,
        'ft': failedAt?.millisecondsSinceEpoch,
        'n': attempts,
      };

  static OutboxItem fromJson(Map j) => OutboxItem(
        id: '${j['id']}',
        method: '${j['method']}',
        path: '${j['path']}',
        label: '${j['label'] ?? ''}',
        body: Map<String, dynamic>.from(j['body'] as Map? ?? {}),
        tag: j['tag'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch((j['t'] as num?)?.toInt() ?? 0),
        failedReason: j['failed'] as String?,
        failedAt: (j['ft'] as num?) == null ? null : DateTime.fromMillisecondsSinceEpoch((j['ft'] as num).toInt()),
        attempts: (j['n'] as num?)?.toInt() ?? 0,
      );
}

/// Queue of writes made offline. Sent in order as soon as the phone is back
/// online (see [NetworkStatus]).
///
/// What happens to an item when it is sent:
///   * accepted                      → removed
///   * no connection                 → kept; sending stops until back online
///   * server busy / down (5xx, 429), session problem (401)
///                                   → kept; sending pauses and retries later
///                                     (5 s, 10 s, 20 s … up to 10 min)
///   * refused (other 4xx)           → kept and marked failed with the reason;
///                                     the user retries or deletes it (chat
///                                     bubble, Profile → Offline use)
class Outbox extends ChangeNotifier {
  Outbox._();
  static final instance = Outbox._();
  static const _key = 'outbox_v1';
  static const _maxBackoff = Duration(minutes: 10);

  final List<OutboxItem> items = [];
  bool _loaded = false;
  bool flushing = false;

  /// After a server error, no automatic sending before this time.
  DateTime? _retryAfter;
  int _serverErrors = 0;

  /// Sends one item; returns normally on success. Set by ApiService.
  /// Throws [OfflineException], [RetryLaterException] or [RejectedException].
  Future<void> Function(OutboxItem item)? sender;

  /// Called after items were delivered (screens reload).
  final delivered = ValueNotifier<int>(0);

  /// Items still waiting to be sent.
  List<OutboxItem> get waiting => items.where((i) => !i.failed).toList();

  /// Items the server refused, waiting for the user to retry or delete.
  List<OutboxItem> get failedItems => items.where((i) => i.failed).toList();

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null) items.addAll((jsonDecode(raw) as List).whereType<Map>().map(OutboxItem.fromJson));
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode([for (final i in items) i.toJson()]));
  }

  Future<OutboxItem> add(String method, String path, Map<String, dynamic> body, {required String label, String? tag}) async {
    await load();
    final item = OutboxItem(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      method: method, path: path, body: body, label: label, tag: tag, createdAt: DateTime.now(),
    );
    items.add(item);
    await _save();
    notifyListeners();
    return item;
  }

  List<OutboxItem> withTag(String tag) => items.where((i) => i.tag == tag).toList();

  /// Forget the server-error pause (e.g. the phone just came back online).
  void resetBackoff() {
    _retryAfter = null;
    _serverErrors = 0;
  }

  /// Send everything waiting, oldest first. Items the server refuses are kept
  /// as failed and sending continues with the next one. [force] ignores the
  /// pause after server errors (user pressed Retry).
  Future<void> flush({bool force = false}) async {
    await load();
    if (flushing || sender == null) return;
    if (!force && _retryAfter != null && DateTime.now().isBefore(_retryAfter!)) return;
    if (waiting.isEmpty) return;
    flushing = true;
    notifyListeners();
    var sent = 0;
    try {
      for (final item in waiting) {
        try {
          await sender!(item);
        } on OfflineException {
          break; // keep it; sent when back online
        } on RetryLaterException {
          item.attempts++;
          await _save();
          _pause();
          break; // keep it and everything after it, in order
        } on RejectedException catch (e) {
          item.failedReason = e.message;
          item.failedAt = DateTime.now();
          await _save();
          notifyListeners();
          continue; // the next items may still be fine
        } catch (e) {
          // unexpected (a bug): keep it visible rather than lose it
          item.failedReason = 'Could not be sent ($e)';
          item.failedAt = DateTime.now();
          await _save();
          notifyListeners();
          continue;
        }
        items.remove(item);
        sent++;
        _serverErrors = 0;
        _retryAfter = null;
        await _save();
        notifyListeners();
      }
    } finally {
      flushing = false;
      notifyListeners();
      if (sent > 0) delivered.value++;
    }
  }

  void _pause() {
    _serverErrors++;
    final seconds = 5 * (1 << (_serverErrors - 1).clamp(0, 10));
    final wait = Duration(seconds: seconds) > _maxBackoff ? _maxBackoff : Duration(seconds: seconds);
    _retryAfter = DateTime.now().add(wait);
    // try again by itself after the pause, if the app is still open
    Timer(wait, () => unawaited(flush()));
  }

  /// Send a failed item again (after the user fixed the reason, or to try anyway).
  Future<void> retry(OutboxItem item) async {
    item.failedReason = null;
    item.failedAt = null;
    await _save();
    notifyListeners();
    resetBackoff();
    await flush(force: true);
  }

  /// Delete an item the user no longer wants to send.
  Future<void> discard(OutboxItem item) async {
    items.remove(item);
    await _save();
    notifyListeners();
  }

  Future<void> clear() async {
    items.clear();
    resetBackoff();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    notifyListeners();
  }
}

/// Thrown by the sender when the server can't be reached.
class OfflineException implements Exception {
  const OfflineException();
}

/// Thrown by the sender when the server is busy or down (5xx, 429) or the
/// session needs attention (401): keep the item and try again later.
class RetryLaterException implements Exception {
  final String message;
  const RetryLaterException(this.message);
  @override
  String toString() => message;
}

/// Thrown by the sender when the server refused the item itself (other 4xx).
class RejectedException implements Exception {
  final String message;
  const RejectedException(this.message);
  @override
  String toString() => message;
}

/// Online / offline state for the banner and auto-refresh.
/// Starts from the phone's connectivity and is corrected by real requests
/// (a request that fails with "no connection" flips it offline; any success flips it online).
class NetworkStatus extends ValueNotifier<bool> {
  NetworkStatus._() : super(true);
  static final instance = NetworkStatus._();

  StreamSubscription? _sub;
  bool _hasNetwork = true;

  /// Bumped every time we come back online — screens listen and reload.
  final backOnline = ValueNotifier<int>(0);

  bool get online => value;

  Future<void> start() async {
    if (_sub != null || kIsWeb) return;
    try {
      final c = Connectivity();
      _onConnectivity(await c.checkConnectivity());
      _sub = c.onConnectivityChanged.listen(_onConnectivity);
    } catch (_) {}
  }

  void _onConnectivity(List<ConnectivityResult> r) {
    _hasNetwork = r.any((x) => x != ConnectivityResult.none);
    if (!_hasNetwork) {
      markOffline();
    } else if (!value) {
      // Network is back; confirm with a real request (the outbox flush does one).
      markOnline();
    }
  }

  Future<bool> isWifi() async {
    try {
      final r = await Connectivity().checkConnectivity();
      return r.contains(ConnectivityResult.wifi) || r.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return false;
    }
  }

  void markOffline() {
    if (value) value = false;
  }

  void markOnline() {
    if (value) return;
    value = true;
    backOnline.value++;
    Outbox.instance.resetBackoff(); // the earlier failures were the network, not the server
    unawaited(Outbox.instance.flush());
  }
}

/// "just now", "5 min ago", "3 h ago", "2 days ago".
String savedAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} day${d.inDays == 1 ? '' : 's'} ago';
}
