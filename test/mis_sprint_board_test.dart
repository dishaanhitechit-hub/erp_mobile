// MIS Boards on mobile: lane building, Sprint Board screen, task move sheet, My Work "Sprint" tile.
// In flutter_test every HTTP request fails, so screens must land on their error / empty state.
import 'package:erp_mobile/screens/mis/my_work_card.dart';
import 'package:erp_mobile/screens/mis/sprint_board_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child) => MaterialApp(home: child);

Map<String, dynamic> _wi(int id, String type, {int? parent, int? sprint = 7, String state = 'To Do', int owner = 1, num? rem}) => {
      'id': id, 'workItemType': type, 'parentId': parent, 'sprintId': sprint, 'state': state,
      'ownerUserId': owner, 'remainingHours': rem, 'taskCode': 'X-$id', 'title': 'Item $id', 'children': <Map>[],
    };

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('construction labels for the stored types', () {
    expect(typeLabel('Epic'), 'Phase');
    expect(typeLabel('Feature'), 'Work Package');
    expect(typeLabel('PBI'), 'Activity');
    expect(typeLabel('Bug'), 'Snag');
    expect(typeLabel('Task'), 'Task');
  });

  test('flattenTree walks children depth-first', () {
    final tree = [
      {..._wi(1, 'Feature', sprint: null), 'children': [
        {..._wi(2, 'PBI', parent: 1), 'children': [_wi(3, 'Task', parent: 2)]},
      ]},
    ];
    expect(flattenTree(tree).map((r) => r['id']), [1, 2, 3]);
  });

  test('buildLanes: one lane per sprint PBI/Bug + other tasks, mine-only filter', () {
    final rows = [
      _wi(1, 'Feature', sprint: null),
      _wi(2, 'PBI', parent: 1),                                   // in sprint, no tasks
      _wi(3, 'Bug', sprint: null),                                // not in sprint but parent of a sprint task
      _wi(4, 'Task', parent: 3, rem: 3),
      _wi(5, 'Task', parent: 2, owner: 2, rem: 5, state: 'In Progress'),
      _wi(6, 'Task', parent: 1, rem: 2),                          // parent is a Feature → "Other tasks"
      _wi(7, 'Task', parent: 2, state: 'Cancelled'),              // hidden
      _wi(8, 'Task', parent: 2, sprint: 9),                       // other sprint → hidden
      _wi(9, 'Task', parent: 2, state: 'Done', rem: 4),
    ];
    final all = buildLanes(rows, 7);
    expect([for (final l in all) l.$1?['id']], [2, 3, null]);
    expect([for (final t in all[0].$2) t['id']], [5, 9]);
    expect([for (final t in all[2].$2) t['id']], [6]);
    expect(remainingOf(all[0].$2), 5);                          // Done task's hours not counted

    final mine = buildLanes(rows, 7, ownerId: 1);
    expect([for (final l in mine) l.$1?['id']], [2, 3, null]);  // lane 2 kept for my Done task 9
    expect([for (final t in mine[0].$2) t['id']], [9]);
    expect(hrs(2.5), '2.5 h');
    expect(hrs(4), '4 h');
  });

  testWidgets('Sprint Board shows the error with retry when the API fails', (t) async {
    await t.pumpWidget(_wrap(const SprintBoardScreen()));
    await t.pumpAndSettle();
    expect(find.text('Sprint Board'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Move sheet: chips + remaining hours when editable; locked text when Done', (t) async {
    final task = {..._wi(5, 'Task', rem: 3, state: 'In Progress'), 'canEdit': true, 'workedSeconds': 600, 'startedAt': 'x'};
    await t.pumpWidget(_wrap(Scaffold(body: TaskMoveSheet(task: task))));
    expect(find.text('Move to'), findsOneWidget);
    for (final c in boardColumns) {
      expect(find.widgetWithText(ChoiceChip, c), findsOneWidget);
    }
    expect(find.text('Remaining hours'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);

    await t.pumpWidget(_wrap(Scaffold(body: TaskMoveSheet(task: {...task, 'state': 'Done'}))));
    expect(find.text('Move to'), findsNothing);
    expect(find.text('This task is Done and locked.'), findsOneWidget);

    await t.pumpWidget(_wrap(Scaffold(body: TaskMoveSheet(task: {...task, 'canEdit': false}))));
    expect(find.text('You can view this task but not change it here.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('My Work card has a Sprint tile', (t) async {
    await t.pumpWidget(_wrap(const Scaffold(body: MyWorkCard())));
    await t.pumpAndSettle();
    expect(find.text('Sprint'), findsOneWidget);
    expect(find.text('my tasks'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
