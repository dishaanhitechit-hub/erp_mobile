// Smart Guide G1: due-date groups, first-visit tour, "?" help sheet,
// Done-with-Undo and the sticky running-task bar.
import 'package:erp_mobile/config/guide_content.dart';
import 'package:erp_mobile/screens/mis/my_tasks_screen.dart';
import 'package:erp_mobile/screens/mis/running_task_bar.dart';
import 'package:erp_mobile/services/task_actions.dart';
import 'package:erp_mobile/widgets/guide_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('due-date groups', () {
    final wed = DateTime(2026, 11, 18, 10); // a Wednesday

    test('each task lands in the right group', () {
      expect(dueBucket({'isOverdue': true, 'dueDate': '2026-11-20'}, wed), DueBucket.overdue);
      expect(dueBucket({'dueDate': '2026-11-17'}, wed), DueBucket.overdue); // past date, flag not set yet
      expect(dueBucket({'dueDate': '2026-11-18'}, wed), DueBucket.today);
      expect(dueBucket({'dueDate': '2026-11-22'}, wed), DueBucket.thisWeek); // Sunday
      expect(dueBucket({'dueDate': '2026-11-23'}, wed), DueBucket.later); // next Monday
      expect(dueBucket({'dueDate': null}, wed), DueBucket.noDate);
      // on a Sunday "this week" is just today
      expect(dueBucket({'dueDate': '2026-11-23'}, DateTime(2026, 11, 22)), DueBucket.later);
    });

    test('groups keep a fixed order and sort by due time, then priority', () {
      final g = groupTasks([
        {'id': 1, 'dueDate': null},
        {'id': 2, 'dueDate': '2026-11-18', 'dueTime': '17:00', 'priority': 'Low'},
        {'id': 3, 'dueDate': '2026-11-18', 'dueTime': '09:00', 'priority': 'Low'},
        {'id': 4, 'isOverdue': true, 'dueDate': '2026-11-10'},
        {'id': 5, 'dueDate': '2026-11-18', 'dueTime': '17:00', 'priority': 'Critical'},
      ], wed);
      expect([for (final (b, _) in g) b], [DueBucket.overdue, DueBucket.today, DueBucket.noDate]);
      expect([for (final t in g[1].$2) t['id']], [3, 5, 2]);
    });
  });

  testWidgets('tour shows once, steps through, and is remembered', (t) async {
    await t.pumpWidget(_wrap(const Scaffold(body: GuideTourCard(screen: 'tasks', topic: GuideContent.tasks))));
    await t.pumpAndSettle();
    expect(find.text(GuideContent.tasks.tour.first.title), findsOneWidget);
    expect(find.text('1/${GuideContent.tasks.tour.length}'), findsOneWidget);
    for (var i = 1; i < GuideContent.tasks.tour.length; i++) {
      await t.tap(find.text('Next'));
      await t.pump();
    }
    await t.tap(find.text('Got it'));
    await t.pumpAndSettle();
    expect(find.text(GuideContent.tasks.tour.last.title), findsNothing);

    final p = await SharedPreferences.getInstance();
    expect(p.getBool('guide_tour_tasks_v${GuideContent.tourVersion}'), isTrue);

    // opening the screen again: no tour
    await t.pumpWidget(_wrap(const Scaffold(body: GuideTourCard(screen: 'tasks', topic: GuideContent.tasks))));
    await t.pumpAndSettle();
    expect(find.text(GuideContent.tasks.tour.first.title), findsNothing);
  });

  testWidgets('My Tasks: "?" opens help; "Show the tour again" brings the tour back', (t) async {
    SharedPreferences.setMockInitialValues({'guide_tour_tasks_v${GuideContent.tourVersion}': true});
    await t.pumpWidget(_wrap(const MyTasksScreen()));
    await t.pumpAndSettle();
    expect(find.text(GuideContent.tasks.tour.first.title), findsNothing);

    await t.tap(find.byTooltip('Help'));
    await t.pumpAndSettle();
    expect(find.text(GuideContent.tasks.purpose), findsOneWidget);
    expect(find.text('Statuses'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Show the tour again'), 200, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('Show the tour again'));
    await t.pumpAndSettle();
    expect(find.text(GuideContent.tasks.tour.first.title), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('New task sheet hints about missing due date and estimate', (t) async {
    await t.pumpWidget(_wrap(const MyTasksScreen()));
    await t.pumpAndSettle();
    await t.tap(find.text('New task'));
    await t.pumpAndSettle();
    expect(find.text(GuideContent.hintNoDueDate), findsOneWidget);
    expect(find.text(GuideContent.hintNoEstimate), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Estimated hours'), '2');
    await t.pump();
    expect(find.text(GuideContent.hintNoEstimate), findsNothing);
  });

  testWidgets('Done waits for Undo; Undo cancels it before anything is sent', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(_wrap(Scaffold(body: Builder(builder: (c) { ctx = c; return const SizedBox(); }))));
    PendingDone.instance.markDone(ctx, {'id': 77, 'taskCode': 'TSK-77'});
    await t.pump();
    await t.pump(const Duration(milliseconds: 500)); // snackbar slides in
    expect(PendingDone.instance.isPending(77), isTrue);
    expect(find.text('TSK-77 marked Done'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(PendingDone.instance.isPending(77), isFalse);
    // the 5 s timer was cancelled: nothing left running
    await t.pump(PendingDone.undoWindow + const Duration(seconds: 1));
    expect(PendingDone.instance.isPending(77), isFalse);
  });

  testWidgets('running-task bar is hidden when no clock is running', (t) async {
    RunningTask.instance.clear();
    await t.pumpWidget(_wrap(const RunningTaskBar(child: Scaffold(body: Text('page')))));
    expect(find.text('page'), findsOneWidget);
    expect(find.byTooltip('Pause'), findsNothing);
  });
}
