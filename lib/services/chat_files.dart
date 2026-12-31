import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'comm_api.dart';

/// Same list and limit as the server (chatting/media_service.py) and the web.
const _kinds = {
  'jpg': 'image', 'jpeg': 'image', 'png': 'image', 'gif': 'image', 'webp': 'image',
  'mp4': 'video', 'webm': 'video', 'mov': 'video',
  'mp3': 'audio', 'wav': 'audio', 'ogg': 'audio', 'm4a': 'audio',
  'pdf': 'file', 'doc': 'file', 'docx': 'file', 'xls': 'file', 'xlsx': 'file',
  'ppt': 'file', 'pptx': 'file', 'txt': 'file', 'csv': 'file', 'zip': 'file',
};
const chatFileLimit = 25 * 1024 * 1024;

String extensionOf(String name) => name.contains('.') ? name.split('.').last.toLowerCase() : '';

String fileSize(num bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
    : '${(bytes / 1024).ceil()} KB';

/// A file chosen on the phone, not sent yet.
class ChatFile {
  final String path, name;
  final int size;
  const ChatFile(this.path, this.name, this.size);

  String? get kind => _kinds[extensionOf(name)];
  bool get isImage => kind == 'image';

  /// Why it cannot be sent, or null.
  String? get problem => kind == null
      ? '$name: this kind of file can\'t be sent'
      : size > chatFileLimit
          ? '$name is larger than ${chatFileLimit >> 20} MB'
          : null;
}

/// Choosing files. Pictures are made smaller by Android itself, and documents
/// are copied piece by piece, so nothing large passes through the app's memory.
class ChatFiles {
  ChatFiles._();
  static final _images = ImagePicker();
  static const _files = MethodChannel('erp/files');
  static const _side = 1920.0, _quality = 80, _camera = 'chatCameraFor';

  static Future<List<ChatFile>> takePhoto(int convId) async {
    // Android may close the app while the camera is open on a small phone;
    // this says which chat the photo was for.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_camera, convId);
    try {
      final x = await _images.pickImage(source: ImageSource.camera, maxWidth: _side, maxHeight: _side, imageQuality: _quality);
      return x == null ? const [] : [await _photo(x)];
    } finally {
      await prefs.remove(_camera);
    }
  }

  static Future<List<ChatFile>> fromGallery() async {
    final list = await _images.pickMultipleMedia(maxWidth: _side, maxHeight: _side, imageQuality: _quality, limit: 10);
    return [for (final x in list.take(10)) await _of(x)];
  }

  /// One photo, for a form.
  static Future<ChatFile?> onePhoto() async {
    final x = await _images.pickImage(source: ImageSource.gallery, maxWidth: _side, maxHeight: _side, imageQuality: _quality);
    return x == null ? null : _of(x);
  }

  /// Larger files come back with their size but are not copied.
  static Future<List<ChatFile>> documents() async {
    final list = await _files.invokeListMethod<Map>('pick', chatFileLimit) ?? const [];
    return [for (final f in list) ChatFile('${f['path'] ?? ''}', '${f['name']}', (f['size'] as num?)?.toInt() ?? 0)];
  }

  /// The photo taken when Android closed the app behind the camera.
  static Future<List<ChatFile>> recovered(int convId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getInt(_camera) != convId) return const [];
      await prefs.remove(_camera);
      final lost = await _images.retrieveLostData();
      return [for (final x in lost.files ?? const <XFile>[]) await _photo(x)];
    } catch (_) {
      return const [];
    }
  }

  /// Opens a saved file with an app of the phone. False when there is none.
  static Future<bool> open(String path) async => await _files.invokeMethod<bool>('open', path) ?? false;

  /// The camera gives a long number for a name; the time says more.
  static Future<ChatFile> _photo(XFile x) async =>
      ChatFile(x.path, 'Photo ${DateFormat('d MMM yyyy, HH.mm.ss').format(DateTime.now())}.jpg', await File(x.path).length());

  static Future<ChatFile> _of(XFile x) async {
    final f = File(x.path);
    return ChatFile(x.path, await sendName(f, x.name.replaceFirst('scaled_', '')), await f.length());
  }

  /// iPhone-style pictures (.heic) come out of the picker as JPEG but keep
  /// their old name, which the server would refuse.
  static Future<String> sendName(File f, String name) async {
    if (_kinds.containsKey(extensionOf(name))) return name;
    final r = await f.open();
    try {
      final head = await r.read(3);
      if (head.length == 3 && head[0] == 0xFF && head[1] == 0xD8 && head[2] == 0xFF) {
        return '${name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name}.jpg';
      }
    } finally {
      await r.close();
    }
    return name;
  }
}

/// Pictures of the chat that were opened on this phone. A picture is fetched
/// when it is tapped, once; after that it comes from here, without internet use.
class ChatPictures {
  ChatPictures._();
  static Directory? _dir;
  static final _have = <String>{};
  static final _busy = <String, Future<void>>{};

  static String _name(String url) => url.split('?').first.split('/').where((s) => s.isNotEmpty).toList().reversed.take(2).join('_').replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  /// Reads once which pictures are here, and drops those not opened for a month.
  static Future<void> prepare() async {
    if (_dir != null) return;
    try {
      final d = await Directory('${(await getTemporaryDirectory()).path}/chat_pictures').create(recursive: true);
      final old = DateTime.now().subtract(const Duration(days: 30));
      await for (final f in d.list()) {
        if (f is! File) continue;
        if (f.path.endsWith('.part') || (await f.lastModified()).isBefore(old)) {
          await f.delete();
        } else {
          _have.add(f.uri.pathSegments.last);
        }
      }
      _dir = d;
    } catch (_) {}
  }

  /// The picture on this phone, or null when it was never opened.
  static File? of(String url) => _dir != null && _have.contains(_name(url)) ? File('${_dir!.path}/${_name(url)}') : null;

  static Future<void> fetch(String url) => _busy[url] ??= () async {
        try {
          await prepare();
          if (_dir == null) throw ApiException('There is no space to save the picture.', 0);
          await ApiService.instance.downloadTo(url, File('${_dir!.path}/${_name(url)}'));
          _have.add(_name(url));
        } finally {
          unawaited(_busy.remove(url));
        }
      }();

  /// A picture just sent need not be fetched again.
  static Future<void> keep(String url, File sent) async {
    try {
      await prepare();
      if (_dir == null) return;
      await sent.copy('${_dir!.path}/${_name(url)}');
      _have.add(_name(url));
    } catch (_) {}
  }

  /// The sender deleted it: gone here too.
  static void drop(String url) {
    final f = of(url);
    if (f == null) return;
    _have.remove(_name(url));
    unawaited(f.delete().then((_) {}, onError: (_) {}));
  }

  static Future<void> clear() async {
    final d = _dir;
    _have.clear();
    _dir = null;
    try { await d?.delete(recursive: true); } catch (_) {}
  }
}

class ChatUpload {
  final int convId;
  final ChatFile file;
  final String caption;
  final int? replyTo;

  /// 0 to 1. Only the bar under this message listens to it.
  final progress = ValueNotifier<double>(0);
  String? error;
  ChatUpload(this.convId, this.file, this.caption, {this.replyTo});
}

/// Files being sent, one after the other. They go on when the chat is closed.
class ChatUploads extends ChangeNotifier {
  ChatUploads._();
  static final instance = ChatUploads._();

  final _list = <ChatUpload>[];
  bool _running = false;

  /// Set by the open chat: fetches the new message before the local one goes.
  Future<void> Function(int convId)? onSent;

  List<ChatUpload> of(int convId) => [for (final u in _list) if (u.convId == convId) u];

  void send(int convId, List<ChatFile> files, String caption, {int? replyTo}) {
    for (final (i, f) in files.indexed) { _list.add(ChatUpload(convId, f, i == 0 ? caption : '', replyTo: i == 0 ? replyTo : null)); }
    notifyListeners();
    _run();
  }

  void retry(ChatUpload u) {
    u.error = null;
    u.progress.value = 0;
    notifyListeners();
    _run();
  }

  void discard(ChatUpload u) {
    _list.remove(u);
    forget(u.file);
    notifyListeners();
  }

  void clear() {
    _list.clear();
    notifyListeners();
  }

  /// Removes the app's own copy (never the user's original).
  static void forget(ChatFile f) => unawaited(File(f.path).delete().then((_) {}, onError: (_) {}));

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    try {
      while (true) {
        final u = _list.where((u) => u.error == null).firstOrNull;
        if (u == null) break;
        try {
          final url = await CommApi.sendFile(u.convId, u.file.path, u.file.name, u.caption, (p) => u.progress.value = p, replyTo: u.replyTo);
          if (u.file.isImage && url != null) await ChatPictures.keep(url, File(u.file.path));
          await onSent?.call(u.convId);
          discard(u);
        } catch (e) {
          u.error = e is ApiException ? e.message : 'The file could not be sent.';
          notifyListeners();
        }
      }
    } finally {
      _running = false;
    }
  }
}
