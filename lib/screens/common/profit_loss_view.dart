import 'package:flutter/material.dart';
import '../../config/profit_loss_layout.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pp_widgets.dart';

/// Project Profit & Loss in the company's fixed format. One value column at a
/// time (a phone is too narrow for five); tap a line to see all of them.
class ProfitLossView extends StatefulWidget {
  final dynamic data;
  final Future<void> Function() onRefresh;
  const ProfitLossView({super.key, required this.data, required this.onRefresh});
  @override
  State<ProfitLossView> createState() => _ProfitLossViewState();
}

const _cols = {'actual': 'Actual', 'booked': 'Booked', 'workDone': 'Work Done', 'stock': 'Stock', 'order': 'Order'};

class _Line {
  final PlRow row;
  final int depth;
  final Map<String, num?> values;
  const _Line(this.row, this.depth, this.values);
  bool get group => row.children.isNotEmpty;
}

class _ProfitLossViewState extends State<ProfitLossView> {
  String _col = 'actual';
  final _open = {'A', 'B', 'B.1', 'B.2'};
  late Map<String, Map> _byCode;
  final _totals = <String, Map<String, num?>>{};

  @override
  void initState() {
    super.initState();
    _index();
  }

  @override
  void didUpdateWidget(ProfitLossView old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _index();
  }

  void _index() {
    _byCode = {for (final r in RecordUtils.extractList(widget.data)) '${r['code'] ?? r['ccCode']}'.trim().toUpperCase(): r};
    _totals.clear();
    Map<String, num?> sum(PlRow r) {
      final v = <String, num?>{for (final k in _cols.keys) k: null};
      if (r.children.isEmpty) {
        final api = _byCode[r.code] ?? const {};
        for (final k in _cols.keys) { v[k] = api[k] is num ? api[k] : num.tryParse('${api[k] ?? ''}'); }
      } else {
        for (final c in r.children) {
          final cv = sum(c);
          for (final k in _cols.keys) { if (cv[k] != null) v[k] = (v[k] ?? 0) + cv[k]!; }
        }
      }
      return _totals[r.ref] = v;
    }
    plRows.forEach(sum);
    // open on the first column that has figures
    if (_result('actual') == null) _col = _cols.keys.firstWhere((k) => _result(k) != null, orElse: () => 'actual');
  }

  num? _result(String k) {
    final a = _totals['A']?[k], b = _totals['B']?[k];
    return a == null && b == null ? null : (a ?? 0) - (b ?? 0);
  }

  String _m(num? v) => v == null ? '–' : RecordUtils.money(v);

  @override
  Widget build(BuildContext context) {
    final lines = <_Line>[];
    void add(PlRow r, int d) {
      lines.add(_Line(r, d, _totals[r.ref]!));
      if (_open.contains(r.ref)) for (final c in r.children) { add(c, d + 1); }
    }
    for (final r in plRows) { add(r, 0); }
    final res = _result(_col);
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
        SliverToBoxAdapter(
          child: Material(
            color: AppColors.bgCard,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text((res ?? 0) < 0 ? 'Loss, ${_cols[_col]!.toLowerCase()}' : 'Profit, ${_cols[_col]!.toLowerCase()}', style: AppText.sub),
                  const SizedBox(height: 2),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(_m(res), style: AppText.hero.copyWith(color: (res ?? 0) < 0 ? AppColors.danger : AppColors.success))),
                ]),
              ),
              SizedBox(
                height: 44,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 0, 8, 10), children: [
                  for (final e in _cols.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: _col == e.key,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) => setState(() => _col = e.key),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
        SliverList.builder(itemCount: lines.length, itemBuilder: (_, i) => _tile(lines[i])),
        SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
      ]),
    );
  }

  Widget _tile(_Line l) {
    final v = l.values[_col];
    return Material(
      color: AppColors.bgCard,
      child: InkWell(
        onTap: () => l.group ? setState(() => _open.contains(l.row.ref) ? _open.remove(l.row.ref) : _open.add(l.row.ref)) : _all(l),
        child: Container(
          margin: EdgeInsets.only(left: 16 + l.depth * 14.0),
          padding: const EdgeInsets.fromLTRB(0, 11, 16, 11),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
          child: Row(children: [
            if (l.group)
              Padding(padding: const EdgeInsets.only(right: 6), child: Icon(_open.contains(l.row.ref) ? Icons.expand_less : Icons.expand_more, size: 20, color: AppColors.textMuted)),
            Expanded(
              child: Text(l.depth == 0 ? l.row.title[0] + l.row.title.substring(1).toLowerCase() : l.row.title,
                  style: AppText.body.copyWith(fontWeight: l.group ? FontWeight.w600 : FontWeight.w400, fontSize: l.depth == 0 ? 15 : 14)),
            ),
            const SizedBox(width: 12),
            Text(_m(v), style: AppText.amount.copyWith(fontSize: 14, fontWeight: l.group ? FontWeight.w600 : FontWeight.w500, color: v == null ? AppColors.textMuted : v < 0 ? AppColors.danger : null)),
          ]),
        ),
      ),
    );
  }

  void _all(_Line l) => showModalBottomSheet<void>(
        context: context,
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.row.title, style: AppText.heading),
                Text('${l.row.ref}, ${l.row.code}', style: AppText.meta),
                const SizedBox(height: 8),
                for (final k in const ['order', 'workDone', 'booked', 'stock', 'actual']) FactRow(_cols[k]!, _m(l.values[k])),
              ]),
            ),
          ]),
        ),
      );
}
