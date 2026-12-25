// Team Task on mobile: the panel shows each member's part with the right buttons
// (member: Start / Mark done on their own part; creator: send back, remove, close),
// the chain text, and the team form. In flutter_test every HTTP call answers 400.
import 'package:erp_mobile/screens/mis/my_tasks_screen.dart';
import 'package:erp_mobile/screens/mis/team_task_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _task({required int? myPartId, required bool creator}) => {
      'id': 1,
      'taskCode': 'TSK-2026-00001',
      'title': 'Pour slab',
      'status': 'In Progress',
      'isTeam': true,
      'isLocked': false,
      'canEdit': creator,
      'canManageTeam': creator,
      'myPartId': myPartId,
      'members': [
        {'id': 10, 'userId': 5, 'userName': 'Ravi', 'part': 'Steel check', 'status': 'Done',
          'completionNote': '120 bars checked', 'reworkCount': 1},
        {'id': 11, 'userId': 1, 'userName': 'Admin', 'part': 'Order concrete', 'status': 'Pending'},
        {'id': 12, 'userId': 7, 'userName': 'Mina', 'part': null, 'status': 'In Progress'},
      ],
    };

Future<void> _pump(WidgetTester t, Map<String, dynamic> task) => t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TeamTaskPanel(
            task: task,
            busy: false,
            run: (fn, ok) async {},
            ask: (title, hint, {initial}) async => null,
            confirm: (title, message) async => false,
          ),
        ),
      ),
    ));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('member sees Start on their own pending part, not creator tools', (t) async {
    await _pump(t, _task(myPartId: 11, creator: false));
    expect(find.text('Team, 1 of 3 parts done'), findsOneWidget);
    expect(find.text('Start my part'), findsOneWidget);
    expect(find.text('120 bars checked'), findsOneWidget);
    expect(find.textContaining('Sent back ×1'), findsOneWidget);
    expect(find.text('Send back'), findsNothing);
    expect(find.text('Add member'), findsNothing);
    expect(find.text('Close task'), findsNothing);
  });

  testWidgets('creator can send back, remove a pending member, add, close early', (t) async {
    await _pump(t, _task(myPartId: null, creator: true));
    expect(find.text('Send back'), findsOneWidget);       // Ravi's Done part
    expect(find.text('Remove'), findsOneWidget);          // Admin is Pending
    expect(find.text('Add member'), findsOneWidget);
    expect(find.text('Close task'), findsOneWidget);      // 1 of 3 done
    expect(find.text('Start my part'), findsNothing);
  });

  testWidgets('a member in progress gets Mark my part done', (t) async {
    await _pump(t, _task(myPartId: 12, creator: false));
    expect(find.text('Mark my part done'), findsOneWidget);
    expect(find.text('No part written'), findsOneWidget);
  });

  test('chain text for team steps', () {
    expect(teamActionText({'action': 'PART_DONE'}), 'finished their part');
    expect(teamActionText({'action': 'PART_SENT_BACK', 'newValue': 'Ravi'}), 'sent Ravi’s part back');
    expect(teamActionText({'action': 'MEMBER_ADDED', 'newValue': 'Mina'}), 'added Mina to the team');
    expect(teamActionText({'action': 'COMMENT'}), isNull);
  });

  testWidgets('team form asks for members and has no Assign / Handover', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: TaskFormSheet(team: true))));
    await t.pumpAndSettle();
    expect(find.text('New team task'), findsOneWidget);
    expect(find.text('Team members (0)'), findsOneWidget);
    expect(find.text('Add member'), findsOneWidget);
    expect(find.textContaining('Handover to'), findsNothing);
    await t.enterText(find.byType(TextField).first, 'Pour slab');
    await t.ensureVisible(find.text('Create team task'));
    await t.tap(find.text('Create team task'));
    await t.pump();
    expect(find.text('Add at least one team member'), findsOneWidget);
  });
}
