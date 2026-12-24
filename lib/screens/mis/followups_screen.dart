import 'package:flutter/material.dart';
import '../../config/access_control.dart';
import '../../config/guide_content.dart';
import '../../services/mis_api.dart';
import '../../services/offline_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/guide_widgets.dart';
import '../../widgets/pp_widgets.dart';
import 'mis_common.dart';
import 'my_tasks_screen.dart' show activityRow;

/// Follow-ups (relay agendas): what is with me now, what waits for my review, everything I am part of.
class FollowupsScreen extends StatefulWidget {
  final int initialTab;
  const FollowupsScreen({super.key, this.initialTab = 0});
  @override
  State<FollowupsScreen> createState() => _FollowupsScreenState();
}

class _FollowupsScreenState extends State<FollowupsScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: const PPAppBar(title: 'My Follow-ups', subtitle: 'Hand-offs and reviews', actions: [
          GuideHelpButton(screen: 'followups', topic: GuideContent.followups, title: 'My Follow-ups'),
        ]),
        body: Column(children: [
          const GuideTourCard(screen: 'followups', topic: GuideContent.followups),
          const SizedBox(height: 8),
          Material(
            color: AppColors.bgCard,
            child: TabBar(
              labelColor: AppColors.accent,
              unselectedLabelColor: AppColors.textMuted,
              indicatorColor: AppColors.accent,
              tabs: const [Tab(text: 'With me'), Tab(text: 'To review'), Tab(text: 'All mine')],
            ),
          ),
          const Expanded(
            child: TabBarView(children: [
              _FollowupList(scope: 'mine', empty: 'Nothing is waiting on you. When someone hands you an agenda, it shows up here.'),
              _FollowupList(scope: 'supervised', boardStatus: 'Review', empty: 'Nothing to review. Agendas you supervise land here when they are returned to you.'),
              _FollowupList(scope: 'involved', empty: 'You are not part of any follow-up yet.'),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _FollowupList extends StatefulWidget {
  final String scope, empty;
  final String? boardStatus;
  const _FollowupList({required this.scope, required this.empty, this.boardStatus});
  @override
  State<_FollowupList> createState() => _FollowupListState();
}

class _FollowupListState extends State<_FollowupList> with AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final items = await MisApi.instance.followups(widget.scope, boardStatus: widget.boardStatus);
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = NetworkStatus.instance.online ? '$e' : GuideContent.offline);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: _loading && _items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ListView(children: [LoadError(_error!, onRetry: _load)])
              : _items.isEmpty
                  ? ListView(children: [const SizedBox(height: 60), EmptyState(icon: Icons.swap_horiz_rounded, title: 'All clear', message: widget.empty)])
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final f = _items[i];
                        final cur = f['currentStep'] as Map?;
                        return Material(
                          color: AppColors.bgCard,
                          borderRadius: BorderRadius.circular(14),
                          child: ListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            onTap: () async {
                              await Navigator.push(context, MaterialPageRoute(builder: (_) => FollowupDetailScreen(id: f['id'] as int)));
                              _load();
                            },
                            title: Text('${f['title']}', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                Pill('${f['boardStatus']}', statusColor(f['boardStatus'])),
                                Text('${f['fuCode']} · ${f['projectCode'] ?? 'Company'}', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                                if (cur != null)
                                  Text('with ${cur['assigneeName']}', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                                if (f['dueDate'] != null)
                                  Text('Target ${fmtDate(f['dueDate'])}',
                                      style: TextStyle(color: f['isOverdue'] == true ? statusColor('Rejected') : AppColors.textSecondary, fontSize: 11)),
                              ]),
                            ),
                            trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                          ),
                        );
                      },
                    ),
    );
  }
}

/// One agenda: details, the relay chain, and what I can do now.
class FollowupDetailScreen extends StatefulWidget {
  final int id;
  const FollowupDetailScreen({super.key, required this.id});
  @override
  State<FollowupDetailScreen> createState() => _FollowupDetailScreenState();
}

class _FollowupDetailScreenState extends State<FollowupDetailScreen> {
  Map<String, dynamic>? _f;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final f = await MisApi.instance.followup(widget.id);
      if (mounted) setState(() { _f = f; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _do(String action, String ok, [Map<String, dynamic> body = const {}]) async {
    setState(() => _busy = true);
    await runAction(context, () async {
      final r = await MisApi.instance.act(widget.id, action, body);
      if (mounted && r.isNotEmpty) setState(() => _f = r);
    }, ok);
    if (mounted) setState(() => _busy = false);
  }

  /// person + note (+ instruction) form used by hand off / reassign / send back / return / close.
  Future<void> _form(String mode) async {
    final f = _f!;
    final needsPerson = mode == 'handoff' || mode == 'assign' || mode == 'reject';
    List<Map<String, dynamic>> people = [];
    if (needsPerson) {
      try {
        people = await MisApi.instance.assignable(f['projectCode'] as String?);
      } catch (_) {}
    }
    if (!mounted) return;
    final steps = (f['steps'] as List? ?? const []).cast<Map>();
    final lastDone = steps.reversed.firstWhere((s) => s['status'] == 'Done', orElse: () => const {});
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _ActionSheet(
        mode: mode,
        people: people,
        defaultPerson: mode == 'reject' ? lastDone['assigneeUserId'] as int? : null,
      ),
    );
    if (result == null) return;
    const ok = {
      'handoff': 'Handed off — they have been notified',
      'assign': 'Assigned — they have been notified',
      'reject': 'Sent back for rework',
      'return': 'Sent to supervisor for review',
      'close': 'Closed',
    };
    await _do(mode, ok[mode]!, result);
  }

  @override
  Widget build(BuildContext context) {
    final f = _f;
    const can = AccessControl.misActionsOnMobile;
    final cur = f?['currentStep'] as Map?;
    final myTurn = can && f?['isMyTurn'] == true;
    final sup = can && f?['canSupervise'] == true && f?['boardStatus'] != 'Done';
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: PPAppBar(title: f?['fuCode'] ?? 'Follow-up', subtitle: f?['title']),
      body: _error != null
          ? LoadError(_error!, onRetry: _load)
          : f == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(12), children: [
                    SectionCard(
                      title: '${f['title']}',
                      margin: EdgeInsets.zero,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          Pill('${f['boardStatus']}', statusColor(f['boardStatus'])),
                          Pill('${f['priority']}', priorityColor(f['priority'])),
                          if (f['isOverdue'] == true) Pill('Overdue', statusColor('Rejected')),
                          if ((f['reworkCount'] ?? 0) > 0) Pill('Rework ×${f['reworkCount']}', statusColor('Review')),
                        ]),
                        if ((f['description'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text('${f['description']}', style: TextStyle(color: AppColors.textPrimary)),
                        ],
                        const SizedBox(height: 8),
                        Text('Supervisor: ${f['supervisorName']} · ${f['projectCode'] ?? 'Company'} · ${f['sprintName'] ?? 'Backlog'}',
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        Text('Target ${fmtDate(f['dueDate'])}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        const SizedBox(height: 6),
                      ]),
                    ),
                    if (myTurn && cur != null) ...[
                      const SizedBox(height: 12),
                      _panel('Your turn · step ${cur['seqNo']}${cur['isRework'] == true ? ' (rework)' : ''}', [
                        if (cur['instruction'] != null)
                          Text('“${cur['instruction']}” — ${cur['assignedByName']}', style: TextStyle(color: AppColors.textPrimary)),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          if (cur['status'] == 'Pending')
                            FilledButton.icon(
                              onPressed: _busy ? null : () => _do('start', 'Started'),
                              style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
                              icon: const Icon(Icons.play_arrow_rounded), label: const Text('Start')),
                          OutlinedButton.icon(onPressed: _busy ? null : () => _form('handoff'),
                              icon: const Icon(Icons.swap_horiz_rounded), label: const Text('Done – hand off')),
                          OutlinedButton.icon(onPressed: _busy ? null : () => _form('return'),
                              icon: const Icon(Icons.undo_rounded), label: const Text('Done – return')),
                        ]),
                      ]),
                    ],
                    if (sup) ...[
                      const SizedBox(height: 12),
                      _panel(f['boardStatus'] == 'Review' ? 'Waiting for your review' : 'Supervisor', [
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          if (f['boardStatus'] == 'Review') ...[
                            FilledButton.icon(
                              onPressed: _busy ? null : () => _form('close'),
                              style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
                              icon: const Icon(Icons.check_circle_rounded), label: const Text('Accept & close')),
                            OutlinedButton.icon(onPressed: _busy ? null : () => _form('reject'),
                                icon: const Icon(Icons.replay_rounded), label: const Text('Send back')),
                          ],
                          OutlinedButton.icon(onPressed: _busy ? null : () => _form('assign'),
                              icon: const Icon(Icons.person_add_alt_1_rounded), label: Text(cur == null ? 'Assign' : 'Reassign')),
                        ]),
                      ]),
                    ],
                    const SizedBox(height: 16),
                    Text('Relay chain', style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    for (final s in (f['steps'] as List? ?? const [])) _step(Map<String, dynamic>.from(s as Map)),
                    if (f['boardStatus'] == 'Review')
                      Padding(padding: const EdgeInsets.only(left: 8, top: 4),
                          child: Text('→ With ${f['supervisorName']} for review', style: TextStyle(color: statusColor('Review'), fontWeight: FontWeight.w600))),
                    const SizedBox(height: 16),
                    Text('History', style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w700)),
                    for (final a in (f['activity'] as List? ?? const [])) activityRow(Map<String, dynamic>.from(a as Map)),
                  ]),
                ),
    );
  }

  Widget _panel(String title, List<Widget> children) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.06),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.25)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title.toUpperCase(), style: TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
          const SizedBox(height: 8),
          ...children,
        ]),
      );

  Widget _step(Map<String, dynamic> s) {
    final active = s['status'] == 'Pending' || s['status'] == 'In Progress';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: active ? AppColors.accent : AppColors.divider),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${s['seqNo']}. ${s['assigneeName']}', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
          Pill('${s['status']}', statusColor(s['status'])),
          if (s['isRework'] == true) Pill('Rework', statusColor('Review')),
          if (s['status'] == 'Done' && s['onTime'] == true) Text('✓ on time', style: TextStyle(color: statusColor('Done'), fontSize: 11)),
          if (s['status'] == 'Done' && s['onTime'] == false) Text('late', style: TextStyle(color: statusColor('Rejected'), fontSize: 11)),
        ]),
        if (s['instruction'] != null) ...[
          const SizedBox(height: 4),
          Text('“${s['instruction']}”', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
        ],
        if (s['completionNote'] != null) ...[
          const SizedBox(height: 4),
          Text('${s['completionNote']}', style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5)),
        ],
        const SizedBox(height: 4),
        Text('Given ${fmtDateTime(s['assignedAt'])}${s['completedAt'] != null ? ' · finished ${fmtDateTime(s['completedAt'])}' : ''}',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
      ]),
    );
  }
}

class _ActionSheet extends StatefulWidget {
  final String mode;
  final List<Map<String, dynamic>> people;
  final int? defaultPerson;
  const _ActionSheet({required this.mode, required this.people, this.defaultPerson});
  @override
  State<_ActionSheet> createState() => _ActionSheetState();
}

class _ActionSheetState extends State<_ActionSheet> {
  int? _person;
  final _note = TextEditingController();
  final _instruction = TextEditingController();

  @override
  void initState() {
    super.initState();
    _person = widget.defaultPerson;
  }

  @override
  void dispose() {
    _note.dispose();
    _instruction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.mode;
    final needsPerson = m == 'handoff' || m == 'assign' || m == 'reject';
    final title = const {
      'handoff': 'Hand off to the next person',
      'assign': 'Assign / reassign',
      'reject': 'Send back for rework',
      'return': 'Return to supervisor',
      'close': 'Close this follow-up',
    }[m]!;
    final noteRequired = m == 'reject';
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (needsPerson)
            DropdownButtonFormField<int>(
              initialValue: _person,
              isExpanded: true,
              decoration: InputDecoration(labelText: m == 'reject' ? 'Who fixes it' : 'Person (project member)'),
              items: [for (final p in widget.people)
                DropdownMenuItem(value: p['id'] as int, child: Text(p['empCode'] != null ? '${p['name']} (${p['empCode']})' : '${p['name']}'))],
              onChanged: (v) => setState(() => _person = v),
            ),
          if (needsPerson)
            TextField(controller: _instruction, decoration: const InputDecoration(labelText: 'Instruction (what to do)')),
          if (m != 'assign')
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: InputDecoration(labelText: noteRequired ? 'What needs fixing *' : 'Note'),
            ),
          if (needsPerson)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('They get a WhatsApp message.', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.accent, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: () {
              if ((m == 'handoff' || m == 'assign') && _person == null) return;
              if (noteRequired && _note.text.trim().isEmpty) return;
              final body = <String, dynamic>{
                if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                if (_instruction.text.trim().isNotEmpty) 'instruction': _instruction.text.trim(),
                if (_person != null && m == 'handoff') 'nextAssigneeUserId': _person,
                if (_person != null && (m == 'assign' || m == 'reject')) 'assigneeUserId': _person,
              };
              Navigator.pop(context, body);
            },
            child: const Text('Confirm'),
          ),
        ]),
      ),
    );
  }
}
