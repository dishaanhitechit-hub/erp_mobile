import 'package:flutter/material.dart';
import '../../config/access_control.dart';
import '../../services/mis_api.dart';
import '../../theme/app_theme.dart';
import 'mis_common.dart';
import 'my_tasks_screen.dart' show PersonPicker;

/// Team Task block of the task detail screen (same rules as the web TeamTaskPanel):
///  • each member starts their own part and finishes it with a note;
///  • the creator adds members, edits a part, removes someone who has not started,
///    sends a Done part back, closes the task early, cancels / restores it.
/// The task's status follows the parts on the server.
class TeamTaskPanel extends StatelessWidget {
  final Map<String, dynamic> task;
  final bool busy;
  /// Runs an API call, shows [ok] and reloads the task.
  final Future<void> Function(Future<void> Function() fn, String ok) run;
  /// Asks for a line of text (null = cancelled).
  final Future<String?> Function(String title, String hint, {String? initial}) ask;
  final Future<bool> Function(String title, String message) confirm;

  const TeamTaskPanel({super.key, required this.task, required this.busy, required this.run,
      required this.ask, required this.confirm});

  @override
  Widget build(BuildContext context) {
    const can = AccessControl.misActionsOnMobile;
    final id = task['id'] as int;
    final members = [for (final m in (task['members'] as List? ?? const [])) Map<String, dynamic>.from(m as Map)];
    final done = members.where((m) => m['status'] == 'Done').length;
    final manage = can && task['canManageTeam'] == true;
    final status = '${task['status']}';
    final live = task['isLocked'] != true && status != 'Cancelled';
    final api = MisApi.instance;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: teamColor.withValues(alpha: 0.05),
        border: Border.all(color: teamColor.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.groups_rounded, size: 18, color: teamColor),
          const SizedBox(width: 6),
          Text('TEAM · $done/${members.length} PARTS DONE',
              style: const TextStyle(color: teamColor, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: members.isEmpty ? 0 : done / members.length,
            minHeight: 5,
            backgroundColor: teamColor.withValues(alpha: 0.12),
            color: statusColor('Done'),
          ),
        ),
        for (final m in members) _member(context, m, id, manage && live, live, members.length),
        if (manage && live) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _addMember(context, id, members),
            icon: const Icon(Icons.person_add_alt_rounded),
            label: const Text('Add member'),
          ),
        ],
        if (can && task['canEdit'] == true) ...[
          const Divider(height: 22),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (live && done > 0 && done < members.length)
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirm('Close ${task['taskCode']} now?',
                            'Parts still open are marked Closed and the task is locked as Done.')) {
                          run(() => api.setTaskStatus(id, 'Done'), 'Team task closed');
                        }
                      },
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: const Text('Close task'),
              ),
            if (live)
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirm('Cancel ${task['taskCode']}?',
                            'Members can no longer move their parts. It can be restored.')) {
                          run(() => api.setTaskStatus(id, 'Cancelled'), 'Cancelled');
                        }
                      },
                icon: const Icon(Icons.block_rounded),
                label: const Text('Cancel'),
              ),
            if (status == 'Cancelled')
              OutlinedButton.icon(
                onPressed: busy ? null : () => run(() => api.setTaskStatus(id, 'To Do'), 'Restored'),
                icon: const Icon(Icons.restore_rounded),
                label: const Text('Restore'),
              ),
          ]),
        ],
        if (task['myPartId'] == null && task['canEdit'] != true)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('You can follow this task; only members move their own parts.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
          ),
      ]),
    );
  }

  Widget _member(BuildContext context, Map<String, dynamic> m, int id, bool manage, bool live, int count) {
    const can = AccessControl.misActionsOnMobile;
    final api = MisApi.instance;
    final mid = m['id'] as int;
    final mine = mid == task['myPartId'];
    final st = '${m['status']}';
    final small = TextStyle(color: AppColors.textMuted, fontSize: 11);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        border: Border.all(color: mine ? AppColors.accent.withValues(alpha: 0.5) : AppColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${m['userName']}${m['empCode'] != null ? ' (${m['empCode']})' : ''}${mine ? ' · you' : ''}',
                style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
          ),
          Pill(st, partColor(st)),
        ]),
        const SizedBox(height: 4),
        Text((m['part'] ?? '').toString().isEmpty ? 'No part written' : '${m['part']}',
            style: TextStyle(color: (m['part'] ?? '').toString().isEmpty ? AppColors.textMuted : AppColors.textPrimary)),
        if (m['startedAt'] != null || m['completedAt'] != null || (m['reworkCount'] ?? 0) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text([
              if (m['startedAt'] != null) 'Started ${fmtDateTime(m['startedAt'])}',
              if (m['completedAt'] != null) 'Done ${fmtDateTime(m['completedAt'])}',
              if ((m['reworkCount'] ?? 0) > 0) 'Sent back ×${m['reworkCount']}',
            ].join(' · '), style: small),
          ),
        if (st == 'Done' && m['completionNote'] != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: statusColor('Done').withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
            child: Text('${m['completionNote']}', style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
          ),
        // my own part
        if (can && mine && live && st == 'Pending')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton.icon(
              onPressed: busy ? null : () => run(() => api.startTeamPart(id, mid), 'Your part is started'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start my part'),
            ),
          ),
        if (can && mine && live && st == 'In Progress')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      final note = await ask('Mark my part done', 'What did you do?');
                      if (note != null && note.isNotEmpty) run(() => api.finishTeamPart(id, mid, note), 'Your part is done');
                    },
              style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
              icon: const Icon(Icons.check_circle_rounded),
              label: const Text('Mark my part done'),
            ),
          ),
        // creator
        if (manage)
          Wrap(spacing: 4, children: [
            if (st == 'Pending' || st == 'In Progress')
              TextButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        final part = await ask('${m['userName']}’s part', 'What this person does', initial: m['part']?.toString());
                        if (part != null) run(() => api.editTeamPart(id, mid, part), 'Part updated');
                      },
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Edit part'),
              ),
            if (st == 'Done')
              TextButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        final reason = await ask('Send back to ${m['userName']}', 'What must be redone?');
                        if (reason != null && reason.isNotEmpty) {
                          run(() => api.sendBackTeamPart(id, mid, reason), 'Part sent back');
                        }
                      },
                icon: const Icon(Icons.undo_rounded, size: 16),
                label: const Text('Send back'),
              ),
            if (st == 'Pending' && count > 1)
              TextButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        if (await confirm('Remove ${m['userName']}?', 'They have not started; their part is dropped.')) {
                          run(() => api.removeTeamMember(id, mid), 'Member removed');
                        }
                      },
                style: TextButton.styleFrom(foregroundColor: AppColors.accent3),
                icon: const Icon(Icons.person_remove_alt_1_rounded, size: 16),
                label: const Text('Remove'),
              ),
          ]),
      ]),
    );
  }

  Future<void> _addMember(BuildContext context, int id, List<Map<String, dynamic>> members) async {
    final taken = {for (final m in members) m['userId']};
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => PersonPicker(
        title: 'Add team member',
        load: () async => [for (final u in await MisApi.instance.teamUsers()) if (!taken.contains(u['id'])) u],
      ),
    );
    if (picked == null || picked.isEmpty) return;
    final part = await ask('${picked['name']}’s part', 'What this person does (optional)');
    if (part == null) return;
    await run(() => MisApi.instance.addTeamMember(id, picked['id'] as int, part), '${picked['name']} added');
  }
}

/// Chain text for team actions (shared with the activity list).
String? teamActionText(Map<String, dynamic> a) => switch (a['action']) {
      'MEMBER_ADDED' => 'added ${a['newValue'] ?? ''} to the team',
      'MEMBER_REMOVED' => 'removed ${a['oldValue'] ?? ''} from the team',
      'PART_UPDATED' => 'changed ${a['newValue'] ?? ''}’s part',
      'PART_STARTED' => 'started their part',
      'PART_DONE' => 'finished their part',
      'PART_SENT_BACK' => 'sent ${a['newValue'] ?? ''}’s part back',
      'PART_CLOSED' => 'closed ${a['newValue'] ?? ''}’s open part',
      _ => null,
    };
