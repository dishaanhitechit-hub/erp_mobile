import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

/// Unpacks the server's answers on a thread of its own, so a list that is being
/// scrolled never waits for the next page to be read. One worker for the whole
/// app: starting one for every answer would itself cost a frame.
class JsonWorker {
  JsonWorker._();

  /// Shorter answers are read faster than they are handed over.
  static const _small = 6 * 1024;

  static SendPort? _to;
  static Future<SendPort>? _starting;
  static final _waiting = <int, Completer<dynamic>>{};
  static int _n = 0;

  static Future<dynamic> decode(Uint8List bytes) async {
    if (bytes.length < _small) return jsonDecode(utf8.decode(bytes));
    final SendPort to;
    try {
      to = _to ?? await (_starting ??= _start());
    } catch (_) {
      _starting = null;
      return jsonDecode(utf8.decode(bytes)); // no second thread: read it here
    }
    final id = _n++, done = _waiting[id] = Completer<dynamic>();
    to.send((id, TransferableTypedData.fromList([bytes])));
    return done.future;
  }

  static Future<SendPort> _start() async {
    final from = RawReceivePort(), ready = Completer<SendPort>();
    from.handler = (dynamic m) {
      if (m is SendPort) {
        _to = m;
        ready.complete(m);
        return;
      }
      final (int id, bool ok, dynamic value) = m as (int, bool, dynamic);
      final c = _waiting.remove(id);
      ok ? c?.complete(value) : c?.completeError(FormatException('$value'));
    };
    await Isolate.spawn(_run, from.sendPort, debugName: 'json');
    return ready.future;
  }

  static void _run(SendPort back) {
    final inbox = RawReceivePort();
    inbox.handler = (dynamic m) {
      final (int id, TransferableTypedData data) = m as (int, TransferableTypedData);
      try {
        back.send((id, true, jsonDecode(utf8.decode(data.materialize().asUint8List()))));
      } catch (e) {
        back.send((id, false, '$e'));
      }
    };
    back.send(inbox.sendPort);
  }
}
