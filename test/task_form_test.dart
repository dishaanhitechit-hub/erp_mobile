import 'package:erp_mobile/screens/mis/mis_common.dart';
import 'package:erp_mobile/screens/mis/my_tasks_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('self task priorities match the server (misTask.py TASK_PRIORITIES)', () {
    expect(taskPriorities, ['Immediate', 'Scheduled']);
    expect(taskPriorities, contains(defaultTaskPriority));
  });

  test('task date rules match the web form', () {
    final d1 = DateTime(2026, 12, 4), d2 = DateTime(2026, 12, 5);
    expect(taskDateError(start: d1, due: d2), isNull);
    expect(taskDateError(start: d2, due: d1), 'Due date is before start date');
    expect(taskDateError(start: d1, startT: const TimeOfDay(hour: 10, minute: 0),
        due: d1, dueT: const TimeOfDay(hour: 9, minute: 0)), 'Due time must be after start time');
    expect(taskDateError(start: d1, startT: const TimeOfDay(hour: 10, minute: 0),
        due: d1, dueT: const TimeOfDay(hour: 11, minute: 0)), isNull);
  });
}
