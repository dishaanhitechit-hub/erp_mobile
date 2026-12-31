import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/access_control.dart';
import '../config/api.dart';
import 'chat_files.dart';
import 'comm_notifier.dart';
import 'offline_sync.dart';
import 'json_worker.dart';
import 'offline_store.dart';

/// Flow (same as the web app):
///   login → pick project → POST /project/enter/{code} → project-scoped token
///   every module call sends `projectCode` + the project token.
class ApiService extends ChangeNotifier {
  ApiService._() {
    Outbox.instance.sender = (item) async {
      try {
        await _send(item.method, item.path, body: item.body, token: _projectToken ?? _loginToken);
      } on ApiException catch (e) {
        if (e.code == 0 || e.code == 408) throw const OfflineException();
        // server busy / down, or the session needs a new login: try again later
        if (e.code == 401 || e.code == 429 || e.code >= 500) throw RetryLaterException(e.message);
        // the server refused this item: keep it and show why
        throw RejectedException(e.message);
      }
    };
  }
  static final instance = ApiService._();

  static const _timeout = Duration(seconds: 30);

  /// One client for the whole app, so the connection to the server stays open
  /// between calls instead of a new secure handshake for every request.
  final http.Client _http = http.Client();

  static Future<dynamic> _decode(http.Response res) async {
    try {
      return await JsonWorker.decode(res.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  String? _loginToken;   // from /auth/login (has the role claim)
  String? _projectToken; // from /project/enter (has project permissions)
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _project;

  Map<String, dynamic>? get currentUser => _user;
  Map<String, dynamic>? get currentProject => _project;
  String? get projectCode => _project?['projectCode']?.toString();
  String get userName => (_user?['username'] ?? 'User').toString();
  String get userRole => (_user?['role'] ?? Roles.user).toString();

  /// Logged-in user's profile photo, served through the API (needs [imageHeaders]).
  /// null when the user has no photo.
  String? get profilePhotoUrl {
    final id = _user?['id'];
    final stored = _user?['profilePicture'];
    if (id == null || stored == null || '$stored'.isEmpty) return null;
    return '${ApiConfig.baseUrl}${ApiConfig.userFile}/$id/profile?v=${Uri.encodeComponent('$stored')}';
  }

  /// Auth header for loading protected images (Image.network headers).
  Map<String, String> get imageHeaders =>
      {if ((_projectToken ?? _loginToken) != null) 'Authorization': 'Bearer ${_projectToken ?? _loginToken}'};

  /// Reload the user's profile info (photo) from /auth/me. Never throws.
  Future<void> refreshMe() async {
    if (_loginToken == null || _user == null) return;
    try {
      final data = await _send('GET', ApiConfig.me, token: _loginToken);
      final me = data is List && data.isNotEmpty ? data.first : data;
      if (me is! Map) return;
      final pic = me['profilePicture'];
      if (pic == _user!['profilePicture']) return;
      _user = {..._user!, 'profilePicture': pic};
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user', jsonEncode(_user));
      notifyListeners();
    } catch (_) {
      // keep the initials avatar
    }
  }

  Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    _loginToken = prefs.getString('token');
    _projectToken = prefs.getString('projectToken');
    final u = prefs.getString('user');
    final p = prefs.getString('project');
    final perms = prefs.getString('permissions');
    if (u != null) _user = jsonDecode(u);
    if (p != null) _project = jsonDecode(p);
    if (perms != null) AccessControl.serverPermissions = Map<String, dynamic>.from(jsonDecode(perms));
    AccessControl.role = userRole;
    unawaited(refreshMe());
    return _loginToken != null;
  }

  Map<String, String> _headers(String? token) => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<Map<String, dynamic>> login(String username, String password) async {
    final res = await _http
        .post(
          Uri.parse('${ApiConfig.baseUrl}${ApiConfig.login}'),
          headers: _headers(null),
          body: jsonEncode({'loginUserName': username, 'password': password}),
        )
        .timeout(_timeout);
    final Map<String, dynamic> body;
    try {
      body = jsonDecode(res.body) as Map<String, dynamic>;
    } on FormatException {
      throw ApiException('Server error (${res.statusCode}). Please try again later.', res.statusCode);
    }
    final list = body['data'];
    final user = list is List && list.isNotEmpty ? Map<String, dynamic>.from(list.first) : null;
    if (res.statusCode != 200 || user?['token'] == null) {
      return {'message': body['message'] ?? 'Invalid credentials'};
    }
    _loginToken = user!['token'];
    _projectToken = null;
    _project = null;
    _user = Map<String, dynamic>.from(user)..remove('token');
    AccessControl.role = userRole;
    AccessControl.serverPermissions = {};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', _loginToken!);
    await prefs.setString('user', jsonEncode(_user));
    await prefs.remove('projectToken');
    await prefs.remove('project');
    await prefs.remove('permissions');
    notifyListeners();
    unawaited(refreshMe());
    return {'token': _loginToken, 'user': _user};
  }

  Future<void> logout() async {
    // stop notifications first — unregistering the push token needs the login token
    await CommNotifier.instance.stop();
    await CommNotifier.clearSeen();
    _loginToken = null;
    _projectToken = null;
    _user = null;
    _project = null;
    AccessControl.serverPermissions = {};
    AccessControl.role = '';
    ApprovalAccess.set(false);
    final prefs = await SharedPreferences.getInstance();
    for (final k in ['token', 'projectToken', 'user', 'project', 'permissions', 'recent_searches', 'approver_elsewhere']) {
      await prefs.remove(k);
    }
    await OfflineSync.instance.forget();
    await OfflineStore.instance.clear();
    await Outbox.instance.clear();
    ChatUploads.instance.clear();
    await ChatPictures.clear();
    notifyListeners();
  }

  // ── Projects ──────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> projects() async {
    final data = await _cached('GET ${ApiConfig.projectList}',
        (raw) => _send('GET', ApiConfig.projectList, token: _loginToken, allow404: true, onRaw: raw));
    if (data is! List) return [];
    return data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> enterProject(Map<String, dynamic> project) async {
    final code = project['projectCode'];
    final data = await _send('POST', '${ApiConfig.enterProject}/$code',
        token: _loginToken, body: {'projectCode': code});
    final first = data is List && data.isNotEmpty ? data.first : data;
    final token = first is Map ? first['token'] : null;
    if (token == null) throw ApiException('Could not open project $code', 400);
    _projectToken = token;
    _project = project;
    final perms = first['permissions'];
    AccessControl.serverPermissions = perms is Map ? Map<String, dynamic>.from(perms) : {};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('projectToken', token);
    await prefs.setString('project', jsonEncode(project));
    await prefs.setString('permissions', jsonEncode(AccessControl.serverPermissions));
    notifyListeners();
  }

  // ── Generic GET used by every module ──────────────────────────────────────

  /// Saved copies are used when offline. [onCached] is told when the answer
  /// came from the saved copy (and how old it is). [alias] is a lasting name
  /// for a request whose parameters change by themselves (today's date): when
  /// the exact request is not saved, the last one with that name is used.
  Future<dynamic> get(String path,
      {Map<String, String>? params, bool projectScoped = true, String? alias, void Function(DateTime savedAt)? onCached}) {
    final q = <String, String>{...?params};
    if (projectScoped && projectCode != null) q['projectCode'] = projectCode!;
    // The backend answers "no records" with 404 + empty data, so treat it as empty.
    Future<dynamic> fetch(void Function(Uint8List) raw) =>
        _send('GET', path, params: q, token: _projectToken ?? _loginToken, allow404: true, onRaw: raw);
    if (!_cacheable(path)) return fetch((_) {});
    final keys = q.keys.toList()..sort();
    final key = 'GET $path?${[for (final k in keys) '$k=${q[k]}'].join('&')}';
    return _cached(key, fetch, alias: alias, onCached: onCached);
  }

  /// One page of a list (`?page=&limit=`, supported by every list API).
  /// Endpoints that answer with their own object instead of a plain list send
  /// everything at once; then [PageData.hasNext] is false.
  Future<PageData> getPage(String path,
      {Map<String, String>? params, bool projectScoped = true, int page = 1, int limit = 25, String? alias}) async {
    final base = _query(params, projectScoped);
    final q = {...base, 'page': '$page', 'limit': '$limit'};

    try {
      Uint8List? raw;
      final body = await _send('GET', path, params: q, token: _projectToken ?? _loginToken, allow404: true, whole: true, onRaw: (r) => raw = r);
      final data = body is Map && body.containsKey('data') ? body['data'] : body;
      final meta = body is Map ? body['pagination'] : null;
      final m = meta is Map && meta['hasNext'] is bool ? meta : null;
      final keep = {'data': data, 'pagination': m};
      unawaited(raw == null || body is! Map ? OfflineStore.instance.put(_savedKey(path, q), keep) : OfflineStore.instance.putRaw(_savedKey(path, q), raw!, keep, page: true));
      if (alias != null) unawaited(OfflineStore.instance.put(_aliasKey('$alias #$page'), _savedKey(path, q)));
      return PageData(data, total: (m?['total'] as num?)?.toInt(), hasNext: m?['hasNext'] == true);
    } on ApiException catch (e) {
      if (!e.unreachable) rethrow;
      final saved = await savedPage(path, params: params, projectScoped: projectScoped, page: page, limit: limit) ??
          _asPage(await _byAlias(alias == null ? null : '$alias #$page'));
      if (saved != null) return saved;
      throw ApiException('You are offline and this page is not saved on the phone yet. '
          'Open it once with internet, or use "Sync for offline" in Profile.', e.code);
    }
  }

  Map<String, String> _query(Map<String, String>? params, bool projectScoped) =>
      {...?params, if (projectScoped && projectCode != null) 'projectCode': projectCode!};

  String _savedKey(String path, Map<String, String> q) {
    final keys = q.keys.toList()..sort();
    return 'u${_user?['id']}|GET $path?${[for (final k in keys) '$k=${q[k]}'].join('&')}';
  }

  /// The copy of one GET kept on the phone, or null. Never uses the network.
  Future<CachedEntry?> saved(String path, {Map<String, String>? params, bool projectScoped = true}) =>
      OfflineStore.instance.get(_savedKey(path, _query(params, projectScoped)));

  /// The copy of one list page kept on the phone, or null. Page 1 is the full
  /// list from "Sync for offline" when there is one, with anything newer that
  /// was seen since on top.
  Future<PageData?> savedPage(String path,
      {Map<String, String>? params, bool projectScoped = true, int page = 1, int limit = 25}) async {
    final base = _query(params, projectScoped);
    final one = await OfflineStore.instance.get(_savedKey(path, {...base, 'page': '$page', 'limit': '$limit'}));
    final data = one?.data is Map ? one!.data['data'] : null;
    final full = page == 1 ? await OfflineStore.instance.get(_savedKey(path, base)) : null;
    if (full != null) {
      if (one == null || data is! List || full.data is! List || !one.savedAt.isAfter(full.savedAt)) {
        return PageData(full.data, savedAt: full.savedAt);
      }
      final fresh = {for (final r in data) if (r is Map && r['id'] != null) r['id']};
      return PageData([...data, for (final r in full.data as List) if (r is! Map || !fresh.contains(r['id'])) r], savedAt: one.savedAt);
    }
    return _asPage(one);
  }

  String _aliasKey(String alias) => 'u${_user?['id']}|alias|$alias';

  Future<CachedEntry?> _byAlias(String? alias) async {
    if (alias == null) return null;
    final key = (await OfflineStore.instance.get(_aliasKey(alias)))?.data;
    return key is String ? OfflineStore.instance.get(key) : null;
  }

  static PageData? _asPage(CachedEntry? one) {
    if (one == null || one.data is! Map) return null;
    final m = one.data['pagination'];
    return PageData(one.data['data'], savedAt: one.savedAt,
        total: m is Map ? (m['total'] as num?)?.toInt() : null, hasNext: m is Map && m['hasNext'] == true);
  }

  /// A file kept by the ERP (attachment), with the login token.
  Future<http.Response> download(String url) {
    final own = url.startsWith(ApiConfig.baseUrl);
    return _http.get(Uri.parse(url), headers: own ? imageHeaders : null).timeout(const Duration(minutes: 1));
  }

  /// Saves a file of the ERP straight to [to], without holding it in memory.
  Future<void> downloadTo(String url, File to) async {
    final req = http.Request('GET', Uri.parse(url));
    if (url.startsWith(ApiConfig.baseUrl)) req.headers.addAll(imageHeaders);
    final res = await _http.send(req).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw ApiException('The file could not be opened (${res.statusCode}).', res.statusCode);
    await to.parent.create(recursive: true);
    final part = File('${to.path}.part');
    await res.stream.timeout(const Duration(seconds: 30)).pipe(part.openWrite());
    await part.rename(to.path);
  }

  /// Live-only endpoints (call signalling, counters) are never saved.
  static bool _cacheable(String path) =>
      !path.contains('/calls') && !path.contains('/messages/new') && !path.endsWith('/search') && !path.contains('unread-count') &&
      !path.contains('/turn-credentials') && !path.endsWith('/typing');

  /// Run [fetch]; save the answer. If the server can't be reached, return the saved copy.
  Future<dynamic> _cached(String key, Future<dynamic> Function(void Function(Uint8List raw) onRaw) fetch,
      {String? alias, void Function(DateTime savedAt)? onCached}) async {
    final userKey = 'u${_user?['id']}|$key';
    try {
      Uint8List? raw;
      final data = await fetch((r) => raw = r);
      unawaited(raw == null ? OfflineStore.instance.put(userKey, data) : OfflineStore.instance.putRaw(userKey, raw!, data));
      if (alias != null) unawaited(OfflineStore.instance.put(_aliasKey(alias), userKey));
      return data;
    } on ApiException catch (e) {
      if (!e.unreachable) rethrow;
      final saved = await OfflineStore.instance.get(userKey) ?? await _byAlias(alias);
      if (saved == null) {
        throw ApiException('You are offline and this page is not saved on the phone yet. '
            'Open it once with internet, or use "Sync for offline" in Profile.', e.code);
      }
      onCached?.call(saved.savedAt);
      return saved.data;
    }
  }

  /// Generic POST (JSON) with the project token if there is one.
  /// With [queueOffline], a POST made without internet is saved and sent
  /// automatically later; it then returns `{'queued': true}`.
  Future<dynamic> post(String path, {Object? body, bool queueOffline = false, String label = '', String? tag}) async {
    try {
      return await _send('POST', path, body: body, token: _projectToken ?? _loginToken);
    } on ApiException catch (e) {
      if (!queueOffline || (e.code != 0 && e.code != 408)) rethrow;
      await Outbox.instance.add('POST', path, Map<String, dynamic>.from(body as Map? ?? {}), label: label, tag: tag);
      return {'queued': true};
    }
  }

  Future<dynamic> put(String path, {Object? body}) =>
      _send('PUT', path, body: body, token: _projectToken ?? _loginToken);

  /// multipart/form-data POST or PUT (photos, forms with a file). [files] are (field name, file path).
  /// Throws [ApiException] with code 0 / 408 when the server can't be reached.
  Future<dynamic> uploadFiles(String path,
      {Map<String, String> fields = const {}, List<(String, String)> files = const [],
      Map<String, String> names = const {}, void Function(double)? onProgress, Duration timeout = const Duration(minutes: 2), String method = 'POST'}) async {
    final req = _Upload(method, Uri.parse('${ApiConfig.baseUrl}$path'), onProgress);
    final token = _projectToken ?? _loginToken;
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    req.fields.addAll(fields);
    for (final (field, filePath) in files) {
      req.files.add(await http.MultipartFile.fromPath(field, filePath, filename: names[filePath]));
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(await req.send().timeout(timeout));
    } on TimeoutException {
      NetworkStatus.instance.markOffline();
      throw ApiException('Upload is taking too long. Check your connection.', 408);
    } catch (_) {
      NetworkStatus.instance.markOffline();
      throw ApiException('Could not reach the server. Check your internet.', 0);
    }
    NetworkStatus.instance.markOnline();
    dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } catch (_) {
      decoded = null;
    }
    final msg = _reason(decoded, res.statusCode);
    if (res.statusCode == 401 || res.statusCode == 422) throw ApiException('Session expired. Please log in again.', 401);
    if (res.statusCode >= 400) throw ApiException(msg ?? 'Upload failed (${res.statusCode})', res.statusCode);
    return decoded is Map && decoded.containsKey('data') ? decoded['data'] : decoded;
  }

  /// What the server says about a refused request. The chat answers with
  /// "error" only; on a crash that holds program text, which helps nobody.
  static String? _reason(dynamic d, int status) =>
      d is! Map ? null : (d['message'] ?? d['msg'] ?? (status < 500 && d['error'] is String ? d['error'] : null))?.toString();

  /// Generic PATCH / DELETE (JSON), used by group management.
  Future<dynamic> patch(String path, {Object? body}) =>
      _send('PATCH', path, body: body, token: _projectToken ?? _loginToken);
  Future<dynamic> delete(String path) => _send('DELETE', path, token: _projectToken ?? _loginToken);

  /// Logged-in user's id (null before login).
  int? get userId {
    final id = _user?['id'];
    return id is int ? id : int.tryParse('$id');
  }

  Future<dynamic> _send(String method, String path,
      {Map<String, String>? params, Object? body, String? token, bool allow404 = false, bool whole = false, void Function(Uint8List raw)? onRaw}) async {
    var uri = Uri.parse('${ApiConfig.baseUrl}$path');
    if (params != null && params.isNotEmpty) uri = uri.replace(queryParameters: params);
    final http.Response res;
    try {
      final h = _headers(token);
      final b = jsonEncode(body ?? {});
      res = await switch (method) {
        'POST' => _http.post(uri, headers: h, body: b),
        'PATCH' => _http.patch(uri, headers: h, body: b),
        'PUT' => _http.put(uri, headers: h, body: b),
        'DELETE' => _http.delete(uri, headers: h),
        _ => _http.get(uri, headers: h),
      }
          .timeout(_timeout);
    } on TimeoutException {
      NetworkStatus.instance.markOffline();
      throw ApiException('Server is taking too long. Check your connection.', 408);
    } catch (_) {
      NetworkStatus.instance.markOffline();
      throw ApiException('Could not reach the server. Check your internet.', 0);
    }
    NetworkStatus.instance.markOnline();
    final decoded = await _decode(res);
    final msg = _reason(decoded, res.statusCode);
    if (res.statusCode == 401 || res.statusCode == 422) {
      throw ApiException('Session expired. Please log in again.', 401);
    }
    if (res.statusCode == 404 && allow404) return <dynamic>[];
    if (res.statusCode == 403) throw ApiException(msg ?? 'You don\'t have access to this module.', 403);
    if (res.statusCode >= 400) throw ApiException(msg ?? 'Request failed (${res.statusCode})', res.statusCode);
    if (decoded != null) onRaw?.call(res.bodyBytes);
    if (whole) return decoded;
    if (decoded is Map && decoded.containsKey('data')) return decoded['data'];
    return decoded;
  }
}

/// A form with files that tells how much of it has gone out.
class _Upload extends http.MultipartRequest {
  final void Function(double)? onProgress;
  _Upload(super.method, super.url, this.onProgress);

  @override
  http.ByteStream finalize() {
    final out = super.finalize(), tell = onProgress;
    if (tell == null) return out;
    final all = contentLength;
    var gone = 0, last = 0.0;
    return http.ByteStream(out.map((b) {
      gone += b.length;
      final p = gone / all;
      if (p - last >= 0.02 || p >= 1) tell(last = p); // fifty steps are plenty
      return b;
    }));
  }
}

/// One page of a list and whether there is more to load.
class PageData {
  final dynamic data;
  final int? total;
  final bool hasNext;
  final DateTime? savedAt; // set when this is the offline copy
  const PageData(this.data, {this.total, this.hasNext = false, this.savedAt});
}

class ApiException implements Exception {
  final String message;
  final int code;
  ApiException(this.message, this.code);

  /// No connection, a timeout, or the server is down behind its gateway:
  /// the saved copy is better than an error.
  bool get unreachable => code == 0 || code == 408 || code == 502 || code == 503 || code == 504;
  @override
  String toString() => message;
}
