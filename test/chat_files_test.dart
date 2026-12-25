import 'dart:io';
import 'package:erp_mobile/services/api_service.dart';
import 'package:erp_mobile/services/chat_files.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// No test may reach a server.
class _NoNet extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? c) => super.createHttpClient(c)..connectionFactory = (_, __, ___) => throw const SocketException('no network in tests');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _NoNet();
  final dir = Directory.systemTemp.createTempSync('chat');
  File file(String name, List<int> bytes) => File('${dir.path}/$name')..writeAsBytesSync(bytes);

  test('only what the server takes is offered for sending', () {
    expect(const ChatFile('', 'Bill.PDF', 10).problem, isNull);
    expect(const ChatFile('', 'photo.jpeg', 10).isImage, isTrue);
    expect(const ChatFile('', 'app.apk', 10).problem, contains('can\'t be sent'));
    expect(const ChatFile('', 'noextension', 10).problem, contains('can\'t be sent'));
    expect(const ChatFile('', 'big.zip', chatFileLimit + 1).problem, contains('25 MB'));
  });

  test('a picture the picker turned into JPEG gets a name the server knows', () async {
    expect(await ChatFiles.sendName(file('a.heic', [0xFF, 0xD8, 0xFF, 0]), 'IMG_1.heic'), 'IMG_1.jpg');
    expect(await ChatFiles.sendName(file('b.heic', [0, 0, 0, 24]), 'IMG_2.heic'), 'IMG_2.heic');
    expect(await ChatFiles.sendName(file('c.pdf', [1]), 'plan.pdf'), 'plan.pdf');
  });

  test('sizes read the way people say them', () {
    expect(fileSize(900), '1 KB');
    expect(fileSize(3 * 1024 * 1024), '3.0 MB');
  });

  test('a failed file waits for retry or delete, and delete removes only the copy', () async {
    // nothing answers in a test, so sending fails
    final f = file('x.pdf', Uint8List(10)), q = ChatUploads.instance;
    q.send(5, [ChatFile(f.path, 'x.pdf', 10)], 'see this');
    expect(q.of(5).single.caption, 'see this');
    expect(q.of(6), isEmpty);
    for (var i = 0; i < 100 && q.of(5).single.error == null; i++) { await Future<void>.delayed(const Duration(milliseconds: 20)); }
    expect(q.of(5).single.error, isNotNull);
    q.discard(q.of(5).single);
    expect(q.of(5), isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(f.existsSync(), isFalse);
    expect(ApiService.instance, isNotNull);
  });

  test('a picture is on the phone only after it was opened or sent, and goes at sign-out', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    const url = 'https://erp.example/media/communication/conv_5/abc.jpg';
    await ChatPictures.prepare();
    expect(ChatPictures.of(url), isNull);
    await expectLater(ChatPictures.fetch(url), throwsA(anything)); // no network: still not there
    expect(ChatPictures.of(url), isNull);
    await ChatPictures.keep(url, file('sent.jpg', [1, 2, 3]));
    expect(await ChatPictures.of(url)!.readAsBytes(), [1, 2, 3]);
    expect(ChatPictures.of('https://erp.example/media/communication/conv_6/abc.jpg'), isNull);
    await ChatPictures.clear();
    expect(ChatPictures.of(url), isNull);
  });
}
