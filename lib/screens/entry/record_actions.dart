import 'package:flutter/material.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/record_changes.dart';
import '../../theme/app_theme.dart';
import '../../widgets/action_kit.dart';
import '../../widgets/entry_form.dart';
import '../../widgets/pp_widgets.dart';
import 'dlr_form.dart';
import 'indent_form.dart';

/// Modules whose records are entered on the phone with a form, and where the
/// server keeps their actions (/submit/<id>, /approve/<id>…). Daily progress
/// and Job Achievement have pages of their own.
const entryBases = {'indent': '/resource/indent', 'dlr': '/resource/dlr'};

bool canAddRecord(ErpModule m) => m.canEdit && entryBases.containsKey(m.key) && ApiService.instance.projectCode != null;

/// Opens the form: empty, or with a saved record.
Future<void> openEntryForm(BuildContext context, ErpModule m, {int? id}) async {
  final form = switch (m.key) { 'indent' => IndentForm(id: id), 'dlr' => DlrForm(id: id), _ => null };
  if (form != null) await Navigator.push(context, MaterialPageRoute(builder: (_) => form));
}

/// What this user can do with the record on screen, at the foot of its page:
/// Edit and Submit for the site, Approve / Send back / Reject for the approver
/// whose turn it is. The server has the last word on every one of them.
class RecordActions extends StatefulWidget {
  final ErpModule module;
  final Map<String, dynamic> record;
  const RecordActions({super.key, required this.module, required this.record});
  @override
  State<RecordActions> createState() => _RecordActionsState();
}

class _RecordActionsState extends State<RecordActions> {
  bool _busy = false;
  int? _myLevel; // set when it is this user's turn to approve
  String? _asked;

  String get _base => entryBases[widget.module.key]!;
  int? get _id => (widget.record[widget.module.idKey] as num?)?.toInt();

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(RecordActions old) {
    super.didUpdateWidget(old);
    _ask();
  }

  Future<void> _ask() async {
    final status = recordStatus(widget.record);
    if (status == _asked) return;
    _asked = status;
    if (_myLevel != null) setState(() => _myLevel = null);
    if (_id == null || !status.startsWith('Pending') || !widget.module.canApprove) return;
    try {
      final s = await ApiService.instance.get('$_base/my-approval-status/$_id', projectScoped: false);
      if (!mounted || status != _asked) return;
      setState(() => _myLevel = s is Map && s['isPendingForMe'] == true ? (s['myLevel'] as num?)?.toInt() ?? 1 : null);
    } catch (_) {
      _asked = null; // asked again on the next refresh
    }
  }

  Future<void> _run(String done, String path, [Object? body]) async {
    setState(() => _busy = true);
    final ok = await runAction(context, () => ApiService.instance.post('$_base/$path/$_id', body: body), done);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    _asked = null;
    RecordChanges.tell(widget.module.key); // the page and the list load again
  }

  Future<void> _submit() async {
    if (await confirmAction(context, title: 'Submit ${widget.module.title}?', message: 'It goes for approval and cannot be changed after that.', yes: 'Submit')) {
      await _run('Submitted for approval', 'submit');
    }
  }

  Future<void> _decide(String title, String path, String done, {String text = '', bool danger = false}) async {
    final comment = await askComment(context, title: title, yes: title, text: text, danger: danger);
    if (comment != null && mounted) await _run(done, path, {'comments': comment});
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record, project = r['projectCode'];
    // the user's rights are those of the open project
    if (_id == null || (project != null && project != ApiService.instance.projectCode)) return const SizedBox.shrink();
    if (widget.module.canEdit && isOpenRecord(r)) {
      return BottomBar(
        child: Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: _busy ? null : () => openEntryForm(context, widget.module, id: _id), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit'))),
          const SizedBox(width: 10),
          Expanded(child: FilledButton.icon(onPressed: _busy ? null : _submit, icon: const Icon(Icons.send_outlined, size: 18), label: const Text('Submit'))),
        ]),
      );
    }
    if (_myLevel == null) return const SizedBox.shrink();
    return BottomBar(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Waiting for your approval, level $_myLevel', style: AppText.meta),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextButton(
              onPressed: _busy ? null : () => _decide('Reject', 'reject', 'Rejected', danger: true),
              child: Text('Reject', style: TextStyle(color: AppColors.danger)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)), onPressed: _busy ? null : () => _decide('Send back', 'reback', 'Sent back for correction'), child: const Text('Send back', maxLines: 1))),
          const SizedBox(width: 8),
          Expanded(child: FilledButton(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)), onPressed: _busy ? null : () => _decide('Approve', 'approve', 'Approved', text: 'Approved'), child: const Text('Approve', maxLines: 1))),
        ]),
      ]),
    );
  }
}

/// Asks for the comment every decision needs, as on the web. null = cancelled.
Future<String?> askComment(BuildContext context, {required String title, required String yes, String text = '', bool danger = false}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CommentSheet(title: title, yes: yes, text: text, danger: danger),
    );

class _CommentSheet extends StatefulWidget {
  final String title, yes, text;
  final bool danger;
  const _CommentSheet({required this.title, required this.yes, required this.text, required this.danger});
  @override
  State<_CommentSheet> createState() => _CommentSheetState();
}

class _CommentSheetState extends State<_CommentSheet> {
  late final _c = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            Text(widget.title, style: AppText.heading),
            const SizedBox(height: 12),
            EntryText('Comment', _c, required: true, lines: 3, hint: 'Shown in the approval history'),
            ValueListenableBuilder(
              valueListenable: _c,
              builder: (_, v, __) => FilledButton(
                style: widget.danger ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null,
                onPressed: v.text.trim().isEmpty ? null : () => Navigator.pop(context, v.text.trim()),
                child: Text(widget.yes),
              ),
            ),
          ]),
        ),
      );
}
