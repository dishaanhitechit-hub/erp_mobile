import 'package:flutter/material.dart';
import '../../config/access_control.dart';
import '../../services/api_service.dart';
import '../../services/offline_store.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/pp_widgets.dart';
import '../common/session.dart';

/// Issues & Feature Requests — same list as the web /issue-tracker page.
/// Members see every item; editors can report a new issue or request from
/// the phone. Who is a member is set by the super admin on the web.
class IssuesScreen extends StatefulWidget {
  const IssuesScreen({super.key});
  @override
  State<IssuesScreen> createState() => _IssuesScreenState();
}

/// Asks the server whether to show the menu (members list + kill switch).
/// Quiet on failure: the menu just stays hidden.
Future<void> refreshIssueAccess() async {
  try {
    final d = await ApiService.instance.get('/issue-tracker/status', projectScoped: false);
    if (d is Map) IssueAccess.set(show: d['showMenu'] == true, edit: d['canEdit'] == true);
  } catch (_) {}
}

class _IssuesScreenState extends State<IssuesScreen> {
  static const _tabs = {'Open': 'open', 'Done': 'done', 'All': 'all'};
  String _tab = 'Open';
  String? _kind; // null = both, ISSUE, FEATURE
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    NetworkStatus.instance.backOnline.addListener(_load);
  }

  @override
  void dispose() {
    NetworkStatus.instance.backOnline.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final d = await ApiService.instance.get('/issue-tracker/items', projectScoped: false,
          params: {'status': _tabs[_tab]!, if (_kind != null) 'kind': _kind!});
      if (!mounted) return;
      final access = d is Map ? d['access'] : null;
      if (access is Map) IssueAccess.set(show: true, edit: access['canEdit'] == true);
      setState(() { _items = RecordUtils.extractList(d); _loading = false; });
    } on ApiException catch (e) {
      if (e.code == 401 && mounted) return handleSessionExpired(context);
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  Future<void> _report() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
      builder: (_) => const _ReportSheet(),
    );
    if (added == true) {
      setState(() => _tab = 'Open');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const PPAppBar(title: 'Issues & Requests', subtitle: 'Report a problem or ask for a feature'),
      floatingActionButton: IssueAccess.canEdit
          ? FloatingActionButton.extended(
              onPressed: _report,
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
              icon: const Icon(Icons.add_comment_outlined),
              label: const Text('Report'),
            )
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: SegmentedButton<String>(
            segments: [for (final t in _tabs.keys) ButtonSegment(value: t, label: Text(t))],
            selected: {_tab},
            showSelectedIcon: false,
            onSelectionChanged: (s) { setState(() => _tab = s.first); _load(); },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(spacing: 8, runSpacing: 4, children: [
              for (final (k, label) in [(null, 'Everything'), ('ISSUE', 'Issues'), ('FEATURE', 'Feature requests')])
                ChoiceChip(
                  label: Text(label),
                  selected: _kind == k,
                  onSelected: (_) { setState(() => _kind = k); _load(); },
                ),
            ]),
          ),
        ),
        Expanded(child: _body()),
      ]),
    );
  }

  Widget _body() {
    if (_loading) {
      return const SkeletonRows(rows: 8, rowHeight: 92);
    }
    if (_error != null) {
      return EmptyState(icon: Icons.lock_outline, title: 'Not available', message: _error,
          action: OutlinedButton(onPressed: _load, child: const Text('Try again')));
    }
    if (_items.isEmpty) {
      return EmptyState(
        icon: Icons.celebration_outlined,
        title: _tab == 'Open' ? 'Nothing open' : 'Nothing here',
        message: IssueAccess.canEdit ? 'Tap "Report" to add an issue or a feature request.' : null,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.accent,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 90),
        itemCount: _items.length,
        itemBuilder: (_, i) => _IssueCard(item: _items[i]),
      ),
    );
  }
}

String _plain(String html) => html
    .replaceAll(RegExp(r'<br\s*/?>|</p>|</li>|</div>', caseSensitive: false), '\n')
    .replaceAll(RegExp(r'<[^>]+>'), '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();

String _escape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

class _IssueCard extends StatelessWidget {
  final Map<String, dynamic> item;
  const _IssueCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final feature = item['kind'] == 'FEATURE';
    final done = item['isDone'] == true;
    final color = feature ? AppColors.accent : AppColors.warning;
    final text = _plain('${item['bodyHtml'] ?? ''}');
    final comment = '${item['doneComment'] ?? ''}'.trim();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      decoration: BoxDecoration(color: AppColors.bgCard, border: Border(bottom: BorderSide(color: AppColors.divider))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(feature ? Icons.lightbulb_outline : Icons.bug_report_outlined, size: 14, color: color),
              const SizedBox(width: 4),
              Text(feature ? 'Feature' : 'Issue', style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
            ]),
          ),
          const SizedBox(width: 8),
          Text('#${item['id']}', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          const Spacer(),
          if (done)
            Row(children: [
              Icon(Icons.check_circle, size: 16, color: AppColors.success),
              const SizedBox(width: 4),
              Text('Done', style: TextStyle(color: AppColors.success, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
        ]),
        const SizedBox(height: 10),
        Text(text.isEmpty ? '(no text)' : text,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 14, height: 1.35,
                decoration: done ? TextDecoration.lineThrough : null, decorationColor: AppColors.textMuted)),
        if (done && comment.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppColors.inputFill, borderRadius: BorderRadius.circular(8)),
            child: Text('${item['doneByName'] ?? 'Developer'}: $comment',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          [
            if (item['createdByName'] != null) 'By ${item['createdByName']}',
            if (item['createdAt'] != null) RecordUtils.format('createdAt', item['createdAt']),
          ].join(', '),
          style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
        ),
      ]),
    );
  }
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet();
  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _text = TextEditingController();
  String _kind = 'ISSUE';
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    setState(() => _saving = true);
    try {
      final html = t.split('\n').map((l) => '<p>${_escape(l)}</p>').join();
      await ApiService.instance.post('/issue-tracker/items', body: {'kind': _kind, 'bodyHtml': html});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_kind == 'ISSUE' ? 'Issue reported — thank you!' : 'Feature request added — thank you!'),
          behavior: SnackBarBehavior.floating));
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message), behavior: SnackBarBehavior.floating));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Container(width: 40, height: 4,
              decoration: BoxDecoration(color: AppColors.glassBorder, borderRadius: BorderRadius.circular(2))),
        ),
        const SizedBox(height: 14),
        Text('What would you like to report?',
            style: TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'ISSUE', icon: Icon(Icons.bug_report_outlined), label: Text('Something is wrong')),
            ButtonSegment(value: 'FEATURE', icon: Icon(Icons.lightbulb_outline), label: Text('I need a feature')),
          ],
          selected: {_kind},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _kind = s.first),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          autofocus: true,
          minLines: 4,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: _kind == 'ISSUE'
                ? 'Which page, what you did, and what went wrong…'
                : 'What should the ERP do, and for whom…',
            filled: true,
            fillColor: AppColors.bg,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.accent, padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: _saving || _text.text.trim().isEmpty ? null : _save,
          child: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Send'),
        ),
      ]),
    );
  }
}
