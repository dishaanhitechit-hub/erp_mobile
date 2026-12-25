import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../services/api_service.dart';
import '../../services/chat_files.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pp_widgets.dart';
import 'print_view_screen.dart';

String fileNameOf(String url) {
  final n = Uri.tryParse(url)?.pathSegments.lastOrNull ?? url;
  return Uri.decodeComponent(n.replaceAll(RegExp(r'%(?![0-9A-Fa-f]{2})'), '%25'));
}

String _ext(String url) => fileNameOf(url).split('.').last.toLowerCase();
bool isImageUrl(String url) => const {'jpg', 'jpeg', 'png', 'webp', 'gif'}.contains(_ext(url));

/// Opens a file saved on a record: pictures and PDFs inside the app.
/// [saved]: the picture when the phone already has it.
void openAttachment(BuildContext context, String url, String title, {File? saved}) {
  Widget page;
  if (isImageUrl(url)) {
    final from = saved == null ? NetworkImage(url) as ImageProvider : FileImage(saved);
    page = _ImageView(from: from, title: title);
  } else if (_ext(url) == 'pdf') {
    page = PdfViewScreen(title: title, fileName: fileNameOf(url), makePdf: () async => _bytes(url));
  } else {
    unawaited(_openOutside(context, url, title));
    return;
  }
  Navigator.push(context, MaterialPageRoute(builder: (_) => page));
}

/// Word, Excel, sound, video: saved in the app's own space, then opened with the
/// phone's app for it.
Future<void> _openOutside(BuildContext context, String url, String title) async {
  final bar = ScaffoldMessenger.of(context);
  void say(String s, {bool busy = false}) => bar
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s), duration: Duration(seconds: busy ? 60 : 4)));
  try {
    final name = (title.contains('.') ? title : fileNameOf(url)).replaceAll(RegExp(r'[/\\\x00-\x1f]'), '_');
    final f = File('${(await getTemporaryDirectory()).path}/opened/${url.hashCode.toUnsigned(32)}/$name');
    if (!await f.exists()) {
      say('Opening $name', busy: true);
      await ApiService.instance.downloadTo(url, f);
    }
    bar.hideCurrentSnackBar();
    if (!await ChatFiles.open(f.path)) say('No app on this phone can open $name.');
  } on ApiException catch (e) {
    say(e.message);
  } catch (_) {
    say('The file could not be opened. Check your internet.');
  }
}

Future<Uint8List> _bytes(String url) async {
  final r = await ApiService.instance.download(url);
  if (r.statusCode != 200) throw ApiException('The file could not be opened (${r.statusCode}).', r.statusCode);
  return r.bodyBytes;
}

class _ImageView extends StatelessWidget {
  final ImageProvider from;
  final String title;
  const _ImageView({required this.from, required this.title});

  @override
  Widget build(BuildContext context) {
    // Decode near screen size: a 12-megapixel photo would not fit in a small phone's memory.
    final px = (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context) * 2).round().clamp(0, 2400);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: PPAppBar(title: title),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: Image(
            image: ResizeImage(from, width: px, policy: ResizeImagePolicy.fit),
            loadingBuilder: (_, child, p) => p == null ? child : const CircularProgressIndicator(color: Colors.white),
            errorBuilder: (_, __, ___) => Text('This picture could not be loaded.', style: AppText.sub.copyWith(color: Colors.white70)),
          ),
        ),
      ),
    );
  }
}
