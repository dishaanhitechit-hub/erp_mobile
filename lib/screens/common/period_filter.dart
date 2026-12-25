import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/report_params.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pp_widgets.dart';

/// A stretch of days, first and last included.
class Period {
  final String label;
  final DateTime from, to;
  const Period(this.label, this.from, this.to);

  bool has(DateTime? d) {
    if (d == null) return false;
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(from) && !day.isAfter(to);
  }

  static final _f = DateFormat('d MMM yy');
  String get dates => from == to ? _f.format(from) : '${_f.format(from)} to ${_f.format(to)}';

  static List<Period> presets([DateTime? now]) {
    final n = now ?? DateTime.now(), today = DateTime(n.year, n.month, n.day), fy = ReportPeriod.fyStart(today);
    return [
      Period('today', today, today),
      Period('last 7 days', DateTime(n.year, n.month, n.day - 6), today),
      Period('this month', DateTime(n.year, n.month), DateTime(n.year, n.month + 1, 0)),
      Period('last month', DateTime(n.year, n.month - 1), DateTime(n.year, n.month, 0)),
      Period('this financial year', fy, DateTime(fy.year + 1, 3, 31)),
      Period('last financial year', DateTime(fy.year - 1, 4), DateTime(fy.year, 3, 31)),
    ];
  }
}

String _cap(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

/// The dates sheet. Returns null when it is closed without a choice, (null,)
/// for "All dates". When every record is already here ([dates]), each choice
/// says how many it would show.
Future<(Period?,)?> pickPeriod(BuildContext context, Period? now, List<DateTime?>? dates) async {
  final list = Period.presets();
  final custom = now != null && !list.any((p) => p.label == now.label);
  final pick = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SheetHandle(),
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text('Dates', style: AppText.heading)),
          _Choice('All dates', null, dates?.length, now == null, () => Navigator.pop(c, 'all')),
          for (final p in list) _Choice(_cap(p.label), p.dates, dates?.where(p.has).length, now?.label == p.label, () => Navigator.pop(c, p)),
          _Choice('Choose dates', custom ? now.dates : null, null, custom, () => Navigator.pop(c, 'custom')),
          const SizedBox(height: 8),
        ]),
      ),
    ),
  );
  if (pick == null || !context.mounted) return null;
  if (pick is Period) return (pick,);
  if (pick == 'all') return (null,);
  final today = DateUtils.dateOnly(DateTime.now());
  final r = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2015),
    lastDate: DateTime(today.year + 2),
    initialDateRange: now == null ? null : DateTimeRange(start: now.from, end: now.to),
  );
  if (r == null) return null;
  final p = Period('', r.start, r.end);
  return (Period(p.dates, r.start, r.end),);
}

class _Choice extends StatelessWidget {
  final String title;
  final String? sub;
  final int? count;
  final bool on;
  final VoidCallback onTap;
  const _Choice(this.title, this.sub, this.count, this.on, this.onTap);

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppText.body.copyWith(fontSize: 15, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on ? AppColors.accent : null)),
                if (sub != null) Text(sub!, style: AppText.meta),
              ]),
            ),
            if (count != null) Text('$count', style: AppText.amount.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: count == 0 ? AppColors.textMuted : AppColors.textSecondary)),
            if (on) Padding(padding: const EdgeInsets.only(left: 12), child: Icon(Icons.check, size: 20, color: AppColors.accent)),
          ]),
        ),
      );
}
