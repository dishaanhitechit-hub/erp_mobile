// MIS screens (My Work card, My Tasks, Follow-ups, Performance) build and
// recover from a failed network call without throwing. In flutter_test every
// HTTP request answers 400, so each screen must show its error / empty state.
import 'package:erp_mobile/screens/mis/followups_screen.dart';
import 'package:erp_mobile/screens/mis/mis_common.dart';
import 'package:erp_mobile/screens/mis/my_tasks_screen.dart';
import 'package:erp_mobile/screens/mis/my_work_card.dart';
import 'package:erp_mobile/screens/mis/performance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('date helpers', () {
    expect(fmtDate('2026-11-15'), '15-11-2026');
    expect(fmtDate(null), '—');
    expect(isoDay(DateTime(2026, 2, 3)), '2026-02-03');
  });

  test('status / grade colours are fixed per state', () {
    expect(statusColor('Done'), isNot(statusColor('Cancelled')));
    expect(gradeColor('Excellent'), isNot(gradeColor('Needs Improvement')));
  });

  testWidgets('My Work card shows its three tiles even when the API fails', (t) async {
    await t.pumpWidget(_wrap(const Scaffold(body: MyWorkCard())));
    await t.pumpAndSettle();
    expect(find.text('My Work'), findsOneWidget);
    expect(find.text('To-Do'), findsOneWidget);
    expect(find.text('+ Add To-Do'), findsOneWidget);
    expect(find.text('Follow-ups'), findsOneWidget);
    expect(find.text('Score'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('work timer helpers', () {
    expect(fmtDuration(5400), '1h 30m');
    expect(fmtDuration(45), '0m');
    expect(fmtDateTimeParts('2026-12-01', '17:45'), '01-12-2026 17:45');
    expect(fmtDateTimeParts('2026-12-01', null), '01-12-2026');
    // paused: just the saved seconds
    expect(liveSeconds({'workedSeconds': 120, 'isRunning': false}), 120);
    // running: ticks on from when the row was fetched
    expect(liveSeconds({'workedSeconds': 120, 'isRunning': true, '_fetchedAt': 1000}, 61000), 180);
  });

  testWidgets('My Tasks: My / All switch, filters, error with retry', (t) async {
    await t.pumpWidget(_wrap(const MyTasksScreen()));
    await t.pumpAndSettle();
    expect(find.text('My Tasks'), findsWidgets);           // app bar + segment
    expect(find.text('All Tasks'), findsOneWidget);
    await t.tap(find.text('All Tasks'));
    await t.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('New task'), findsOneWidget);       // misActionsOnMobile = true
    await t.tap(find.text('New task'));
    await t.pumpAndSettle();
    expect(find.text('What needs to be done?'), findsOneWidget);
    expect(find.text('Estimated hours'), findsOneWidget);
    expect(find.text('Due date'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Follow-ups: three tabs', (t) async {
    await t.pumpWidget(_wrap(const FollowupsScreen()));
    await t.pumpAndSettle();
    expect(find.text('With me'), findsOneWidget);
    expect(find.text('To review'), findsOneWidget);
    expect(find.text('All mine'), findsOneWidget);
    await t.tap(find.text('To review'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('Performance: month / week switch', (t) async {
    await t.pumpWidget(_wrap(const MyPerformanceScreen()));
    await t.pumpAndSettle();
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
