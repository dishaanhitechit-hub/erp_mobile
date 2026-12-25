import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../services/comm_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import '../common/filtered_report_screen.dart' show FilterCell;
import '../common/period_filter.dart';

/// Finds messages of one chat by words, dates or both. The server searches and
/// sends 30 at a time. Closes with the id of the message that was tapped.
class ChatSearchScreen extends StatefulWidget {
  final int conversationId;
  final String title;
  const ChatSearchScreen({super.key, required this.conversationId, required this.title});
  @override
  State<ChatSearchScreen> createState() => _ChatSearchScreenState();
}

class _ChatSearchScreenState extends State<ChatSearchScreen> {
  final _found = <Map<String, dynamic>>[];
  Timer? _wait;
  String _q = '';
  Period? _period;
  bool _busy = false, _hasMore = false, _done = false;
  String? _error;
  int _gen = 0;

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  bool get _asked => _q.isNotEmpty || _period != null;

  Future<void> _run() async {
    final gen = ++_gen;
    if (!_asked) return setState(() { _found.clear(); _busy = _hasMore = _done = false; _error = null; });
    setState(() { _busy = true; _error = null; });
    await _page(gen, null);
  }

  Future<void> _more() async {
    if (_busy || !_hasMore || _error != null) return;
    _busy = true; // its row is there already
    await _page(_gen, _found.last['id'] as int);
  }

  Future<void> _page(int gen, int? before) async {
    try {
      final r = await CommApi.searchMessages(widget.conversationId, _q, from: _period?.from, to: _period?.to, beforeId: before);
      if (!mounted || gen != _gen) return;
      setState(() {
        if (before == null) _found.clear();
        _found.addAll((r['messages'] as List).whereType<Map>().map((m) => Map<String, dynamic>.from(m)));
        _hasMore = r['hasMore'] == true;
        _busy = false;
        _done = true;
      });
    } catch (e) {
      if (mounted && gen == _gen) setState(() { _busy = false; _error = e is ApiException ? e.message : 'The search did not work. Try again.'; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: 'Search', subtitle: widget.title),
        body: Column(children: [
          Material(
            color: AppColors.bgCard,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: SearchField(
                  hint: 'Words or a file name',
                  autofocus: true,
                  busy: _busy && _done,
                  onChanged: (v) {
                    _wait?.cancel();
                    _wait = Timer(const Duration(milliseconds: 350), () {
                      if (!mounted || v.trim() == _q) return;
                      _q = v.trim();
                      _run();
                    });
                  },
                ),
              ),
              FilterCell('Dates', _period == null ? 'All dates' : _period!.dates, () async {
                FocusScope.of(context).unfocus();
                final p = await pickPeriod(context, _period, null);
                if (p == null || !mounted) return;
                _period = p.$1;
                _run();
              }, highlight: _period != null),
              Divider(height: 1, color: AppColors.divider),
            ]),
          ),
          Expanded(child: _results()),
        ]),
      );

  Widget _results() {
    if (_error != null && _found.isEmpty) return LoadFailed(what: 'the results', message: _error, onRetry: _run);
    if (!_asked) {
      return const EmptyState(icon: Icons.manage_search_outlined, title: 'Find a message', message: 'Type a word or choose dates. Tap a result to see it in the chat.');
    }
    if (_found.isEmpty) {
      return _done && !_busy
          ? const EmptyState(icon: Icons.search_off_outlined, title: 'Nothing found', message: 'Try fewer words or other dates.')
          : const SkeletonRows(rows: 8, rowHeight: 68);
    }
    return SearchScope(
      words: SearchScope.split(_q),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 1200) _more();
          return false;
        },
        child: ListView.builder(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          itemCount: _found.length + (_hasMore ? 1 : 0),
          itemBuilder: (context, i) => i == _found.length
              ? const Padding(padding: EdgeInsets.all(16), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))))
              : _Result(_found[i]),
        ),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  final Map<String, dynamic> m;
  const _Result(this.m);

  @override
  Widget build(BuildContext context) {
    final file = m['fileName'] as String?, text = '${m['content'] ?? ''}'.trim();
    return Material(
      color: AppColors.bgCard,
      child: InkWell(
        onTap: () => Navigator.pop(context, m['id'] as int),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(m['isMine'] == true ? 'You' : '${m['senderName'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.sub.copyWith(fontWeight: FontWeight.w600))),
              Text(CommApi.dayTime(m['sentAt'] as String?), style: AppText.meta),
            ]),
            if (text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: HText(text, maxLines: 3, style: AppText.body)),
            if (file != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  Icon(m['type'] == 'image' ? Icons.image_outlined : Icons.attach_file, size: 16, color: AppColors.textMuted),
                  const SizedBox(width: 5),
                  Expanded(child: HText(file, maxLines: 1, style: AppText.meta)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}
