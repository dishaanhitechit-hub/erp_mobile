import 'package:intl/intl.dart';
import '../config/module_registry.dart';

/// The period a report opens with, and the query it becomes. Shared by the
/// report screen and "Sync for offline", so what is saved is exactly what the
/// screen asks for.
class ReportPeriod {
  final DateTime from, to, asOf, month;
  final int year;
  const ReportPeriod({required this.from, required this.to, required this.asOf, required this.month, required this.year});

  factory ReportPeriod.opening(ErpModule m, [DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    return ReportPeriod(
      from: m.rangeDefaultsToday ? today : fyStart(today), to: today, asOf: today, month: DateTime(n.year, n.month), year: n.year);
  }

  /// Indian financial year: 1 April.
  static DateTime fyStart(DateTime d) => DateTime(d.month >= 4 ? d.year : d.year - 1, 4, 1);

  static final _day = DateFormat('yyyy-MM-dd');

  /// [projectCode]: only when the report is limited to one project.
  Map<String, String> params(ErpModule m, {String? projectCode}) {
    final p = <String, String>{...?m.params};
    switch (m.filter) {
      case ReportFilter.range:
        p[m.fromParam] = _day.format(from);
        p[m.toParam] = _day.format(to);
      case ReportFilter.asOf:
        p[m.dateParam] = _day.format(asOf);
      case ReportFilter.month:
        p[m.dateParam] = m.dateParam == 'month' ? DateFormat('yyyy-MM').format(month) : _day.format(month);
      case ReportFilter.year:
        p[m.dateParam] = '$year';
      case ReportFilter.none:
        break;
    }
    if (m.projectParam != null && projectCode != null) p[m.projectParam!] = projectCode;
    return p;
  }

  /// Name for "this report as it opens". Its dates move every day, so offline
  /// the last saved one is found by this name instead.
  static String alias(ErpModule m, String? projectCode) => 'report ${m.key} ${projectCode ?? ''}';
}
