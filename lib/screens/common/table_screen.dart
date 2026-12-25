import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show Drag, DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import 'detail_screen.dart' show showRecordSheet;
import 'table_model.dart';

/// Every column of a document's lines or a report's rows.
///
/// The names and the headings stay put. A row's cells are painted as one piece
/// and only the columns in view are drawn, so three hundred lines move like
/// three. The sheet folds like a drawing: each fold holds as many columns as
/// fit the screen, stretched to fill it, and a swipe turns to the next one, so
/// no column is ever cut. The scale under the headings shows the folds.
class TableScreen extends StatefulWidget {
  final String title;
  final String? subtitle;
  final List<Map<String, dynamic>> rows;
  final String nameKey;

  /// False while more rows are still on the server: then nothing is added up.
  final bool complete;
  const TableScreen({super.key, required this.title, this.subtitle, required this.rows, required this.nameKey, this.complete = true});
  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  final _side = ScrollController();
  late final _model = TableModel(widget.rows, widget.nameKey);
  late List<Map<String, dynamic>> _rows = widget.rows;
  Drag? _drag;
  String? _by;
  bool _down = true, _wide = false, _searching = false;
  String _q = '';

  List<TableCol> get _cols => _model.cols;
  late final bool _hasUnits = _cols.any((c) => c.unitKey != null);

  // the layout for one width of the screen
  double _forWidth = -1, _forScale = -1, _names = 0;
  List<double> _at = const [], _widths = const []; // left edge and width of each column
  int _folds = 1;
  final _heights = <Map<String, dynamic>, double>{};

  double _measure(String t, TextStyle style, TextScaler scaler, [double max = double.infinity]) {
    final p = TextPainter(text: TextSpan(text: t, style: style), textDirection: TextDirection.ltr, textScaler: scaler)..layout(maxWidth: max);
    final v = max == double.infinity ? p.width : p.height;
    p.dispose();
    return v;
  }

  /// Best split of a heading over two lines.
  double _headWidth(String title, TextStyle style, TextScaler scaler) {
    final w = title.split(' ');
    var best = _measure(title, style, scaler);
    for (var i = 1; i < w.length; i++) {
      final a = _measure(w.sublist(0, i).join(' '), style, scaler), b = _measure(w.sublist(i).join(' '), style, scaler);
      if ((a > b ? a : b) < best) best = a > b ? a : b;
    }
    return best + 1;
  }

  void _lay(double width, double names, double scale, TextStyle style, TextStyle head) {
    if (width == _forWidth && scale == _forScale) return;
    final turned = _forWidth > 0;
    _forWidth = width;
    _forScale = scale;
    _names = names;
    _heights.clear();
    final view = width - names, scaler = TextScaler.linear(scale);
    final need = <double>[
      for (final c in _cols)
        [
          // long words may take two lines, figures never
          c.number ? _measure(c.longest, style, scaler) : _measure(c.longest, style, scaler).clamp(0, 150 * scale),
          _headWidth(c.money ? '${c.title} ₹' : c.title, head, scaler) + 13, // and room for the sort arrow
        ].reduce((a, b) => a > b ? a : b) + 17,
    ];
    _at = [];
    _widths = [];
    var fold = 0, i = 0;
    while (i < need.length) {
      var n = 0, sum = 0.0;
      while (i + n < need.length && (n == 0 || sum + need[i + n] <= view)) { sum += need[i + n]; n++; }
      // the last fold keeps its columns together when it is half empty
      final extra = i + n == need.length && sum < view * 0.6 ? 0.0 : (view - sum) / n;
      var x = fold * view;
      for (var k = i; k < i + n; k++) {
        final w = (need[k] + extra).clamp(0.0, view);
        _at.add(x);
        _widths.add(w);
        x += w;
      }
      i += n;
      fold++;
    }
    _folds = fold;
    if (turned) WidgetsBinding.instance.addPostFrameCallback((_) { if (_side.hasClients) _side.jumpTo(0); });
  }

  /// Tall enough for the whole name and for texts that need more than a line.
  double _heightOf(Map<String, dynamic> r, TextStyle style, double scale) => _heights[r] ??= () {
        final scaler = TextScaler.linear(scale);
        var h = _measure(_model.name(r), style.copyWith(fontWeight: FontWeight.w500), scaler, _names - 24);
        for (final (i, c) in _cols.indexed) {
          if (c.unitKey != null && c.unit(r).isNotEmpty && h < 34 * scale) h = 34 * scale;
          if (c.number) continue;
          final t = c.text(r);
          if (t.length * 5.5 * scale < _widths[i] - 16) continue; // surely one line
          final v = _measure(t, style, scaler, _widths[i] - 16);
          if (v > h) h = v;
        }
        return (h + 20).clamp(46.0 * scale, 330.0 * scale);
      }();

  @override
  void dispose() {
    if (_wide) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _side.dispose();
    super.dispose();
  }

  void _turn() {
    setState(() => _wide = !_wide);
    // turned, every bit of height goes to the lines
    SystemChrome.setEnabledSystemUIMode(_wide ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(_wide ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight] : [DeviceOrientation.portraitUp]);
  }

  /// Largest first, smallest first, then the document's own order again.
  void _sort(TableCol c) {
    HapticFeedback.selectionClick();
    if (_by != c.key) {
      _by = c.key;
      _down = c.number;
    } else if (_down == c.number) {
      _down = !_down;
    } else {
      _by = null;
    }
    setState(_arrange);
  }

  void _arrange() {
    final words = SearchScope.split(_q);
    final list = [
      for (final r in widget.rows)
        if (words.isEmpty || words.every('${_model.name(r)} ${[for (final c in _cols) '${c.text(r)} ${c.unit(r)}'].join(' ')}'.toLowerCase().contains)) r,
    ];
    final col = _by == null ? null : _cols.firstWhere((c) => c.key == _by);
    if (col == null) {
      _rows = list;
      return;
    }
    final keyed = [for (final (i, r) in list.indexed) (col.number ? col.value(r) : col.text(r).toLowerCase(), i, r)];
    keyed.sort((a, b) {
      final x = a.$1, y = b.$1;
      final none = x == null || x == '', noneB = y == null || y == '';
      if (none || noneB) return none == noneB ? a.$2 - b.$2 : none ? 1 : -1;
      final n = x is num && y is num ? x.compareTo(y) : '$x'.compareTo('$y');
      return n == 0 ? a.$2 - b.$2 : _down ? -n : n;
    });
    _rows = [for (final k in keyed) k.$3];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2).scale(1);
        final names = (box.maxWidth * (box.maxWidth > 560 ? 0.28 : 0.33)).clamp(104.0, 260.0);
        final headH = 44.0 * scale;
        final safe = MediaQuery.paddingOf(context);
        final hair = BorderSide(color: AppColors.divider);
        final style = AppText.body.copyWith(fontSize: 13.5, height: 1.25, fontFeatures: const [FontFeature.tabularFigures()]);
        final headStyle = AppText.meta.copyWith(fontWeight: FontWeight.w600, height: 1.2);
        _lay(box.maxWidth - safe.left - safe.right, names, scale, style, headStyle);
        final sums = widget.complete && _q.isEmpty && _model.sums.values.any((v) => v != 0);
        Widget cells(List<String> texts, TextStyle style, {List<String> units = const [], double? share, required double height}) => CustomPaint(
              size: Size.fromHeight(height),
              painter: _CellsPainter(texts: texts, units: units, small: AppText.meta.copyWith(height: 1.2), cols: _cols, at: _at, widths: _widths, side: _side, style: style, scaler: TextScaler.linear(scale), share: share, main: _model.main == null ? -1 : _cols.indexOf(_model.main!), ink: AppColors.accent),
            );
        return Scaffold(
          backgroundColor: AppColors.bgCard,
          appBar: PPAppBar(
            title: widget.title,
            subtitle: widget.subtitle ?? '${widget.rows.length} lines',
            actions: [
              if (widget.rows.length > 10)
                IconButton(
                  tooltip: _searching ? 'Close search' : 'Search',
                  icon: Icon(_searching ? Icons.search_off : Icons.search, color: Colors.white),
                  onPressed: () => setState(() { _searching = !_searching; if (!_searching) { _q = ''; _arrange(); } }),
                ),
              IconButton(tooltip: _wide ? 'Turn back' : 'Turn sideways', icon: const Icon(Icons.screen_rotation_outlined, color: Colors.white, size: 22), onPressed: _turn),
            ],
          ),
          body: SearchScope(
            words: SearchScope.split(_q),
            child: Padding(
              padding: EdgeInsets.only(left: safe.left, right: safe.right),
              child: GestureDetector(
                dragStartBehavior: DragStartBehavior.down,
                onHorizontalDragStart: (d) => _drag = _side.position.drag(d, () => _drag = null),
                onHorizontalDragUpdate: (d) => _drag?.update(d),
                onHorizontalDragEnd: (d) => _drag?.end(d),
                onHorizontalDragCancel: () => _drag?.cancel(),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_searching)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: SearchField(hint: 'Search ${widget.rows.length} lines', autofocus: true, onChanged: (v) => setState(() { _q = v; _arrange(); })),
                    ),
                  if (_model.same.isNotEmpty && box.maxHeight > 480)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
                      child: Text.rich(
                        TextSpan(style: AppText.sub, children: [
                          const TextSpan(text: 'Same on every line: '),
                          for (final (i, (k, v)) in _model.same.indexed) ...[
                            if (i > 0) const TextSpan(text: ', '),
                            TextSpan(text: '$k '),
                            TextSpan(text: v, style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w500)),
                          ],
                        ]),
                      ),
                    ),
                  // headings
                  Container(
                    height: headH + 7,
                    decoration: BoxDecoration(color: AppColors.bg),
                    child: Row(children: [
                      SizedBox(
                        width: names,
                        child: Padding(padding: const EdgeInsets.only(left: 16), child: Align(alignment: Alignment.centerLeft, child: Text(_q.isEmpty ? 'Line' : '${_rows.length} found', style: AppText.meta))),
                      ),
                      Expanded(
                        child: Stack(children: [
                          // the one real sideways scroller; everything else follows it
                          SingleChildScrollView(
                            controller: _side,
                            scrollDirection: Axis.horizontal,
                            physics: const PageScrollPhysics(parent: ClampingScrollPhysics()),
                            child: SizedBox(width: _folds * (_forWidth - names), height: headH, child: Stack(children: [
                              for (final (i, c) in _cols.indexed)
                                Positioned(left: _at[i], width: _widths[i], top: 0, bottom: 0, child: Semantics(
                                  button: true,
                                  hint: 'Sort',
                                  child: InkWell(
                                    onTap: () => _sort(c),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                      alignment: c.number ? Alignment.centerRight : Alignment.centerLeft,
                                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                                        if (_by == c.key) Icon(_down ? Icons.south : Icons.north, size: 12, color: AppColors.accent),
                                        Flexible(
                                          child: Text(c.money ? '${c.title} ₹' : c.title, maxLines: 2, textAlign: c.number ? TextAlign.right : null,
                                              style: headStyle.copyWith(color: _by == c.key ? AppColors.accent : AppColors.textSecondary)),
                                        ),
                                      ]),
                                    ),
                                  ),
                                )),
                            ])),
                          ),
                          Positioned(
                            left: 0, right: 0, bottom: 0, height: 7,
                            child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _ScalePainter(_side, _folds, AppColors.textMuted, AppColors.accent)))),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                  Expanded(
                    child: _rows.isEmpty
                        ? const EmptyState(icon: Icons.search_off_outlined, title: 'No matching line')
                        : ListView.builder(
                            itemExtentBuilder: (i, _) => i < _rows.length ? _heightOf(_rows[i], style, scale) : null,
                            itemCount: _rows.length,
                            padding: EdgeInsets.only(bottom: sums ? 0 : safe.bottom),
                            itemBuilder: (_, i) {
                              final r = _rows[i], name = _model.name(r), texts = [for (final c in _cols) c.text(r)], rowH = _heightOf(r, style, scale);
                              return Semantics(
                                label: '$name. ${[for (final (k, c) in _cols.indexed) if (texts[k].isNotEmpty) '${c.title} ${texts[k]} ${c.unit(r)}'.trim()].join(', ')}',
                                excludeSemantics: true,
                                button: true,
                                child: InkWell(
                                  onTap: () => showRecordSheet(context, r, name),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(border: Border(bottom: hair)),
                                    child: Row(children: [
                                      Container(
                                        width: names,
                                        height: rowH,
                                        padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                                        alignment: Alignment.centerLeft,
                                        decoration: BoxDecoration(border: Border(right: hair)),
                                        child: HText(name.isEmpty ? 'Line ${i + 1}' : name, maxLines: 18, style: style.copyWith(fontWeight: FontWeight.w500)),
                                      ),
                                      Expanded(
                                        child: ClipRect(
                                          child: cells(texts, style, units: _hasUnits ? [for (final c in _cols) c.unit(r)] : const [], height: rowH, share: _model.main == null || _model.mainMax == 0 ? null : (_model.main!.value(r) ?? 0) / _model.mainMax),
                                        ),
                                      ),
                                    ]),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  if (sums)
                    Container(
                      height: headH + 4 + safe.bottom,
                      padding: EdgeInsets.only(bottom: safe.bottom),
                      // a double rule, as under any total in a ledger
                      decoration: BoxDecoration(color: AppColors.bgCard, border: Border(top: BorderSide(color: AppColors.textSecondary))),
                      child: Container(
                        margin: const EdgeInsets.only(top: 2),
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.textSecondary))),
                        child: Row(children: [
                          SizedBox(width: names, child: Padding(padding: const EdgeInsets.only(left: 16), child: Text('Total', style: AppText.title.copyWith(fontSize: 14)))),
                          Expanded(
                            child: ClipRect(
                              child: cells([for (final c in _cols) _model.sums[c.key] == null ? '' : c.total(_model.sums[c.key]!)], style.copyWith(fontWeight: FontWeight.w700), height: headH),
                            ),
                          ),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        );
      });
}

/// The cells of one row, painted in one go. Texts are measured when they first
/// come into view and kept for as long as the row is on screen.
class _CellsPainter extends CustomPainter {
  final List<String> texts, units;
  final TextStyle small;
  final List<TableCol> cols;
  final List<double> at, widths;
  final ScrollController side;
  final TextStyle style;
  final TextScaler scaler;
  final double? share;
  final int main;
  final Color ink;
  _CellsPainter({required this.texts, required this.units, required this.small, required this.cols, required this.at, required this.widths, required this.side, required this.style, required this.scaler, required this.share, required this.main, required this.ink})
      : super(repaint: side);

  late final _laid = List<TextPainter?>.filled(cols.length, null), _under = List<TextPainter?>.filled(cols.length, null);

  @override
  void paint(Canvas canvas, Size size) {
    final shift = side.hasClients ? side.offset : 0.0;
    for (var i = 0; i < cols.length; i++) {
      final left = at[i] - shift;
      if (left >= size.width) break;
      if (left + widths[i] <= 0 || texts[i].isEmpty) continue;
      final room = widths[i] - 16;
      final t = _laid[i] ??= TextPainter(text: TextSpan(text: texts[i], style: style), textDirection: TextDirection.ltr, maxLines: cols[i].number ? 1 : 18, ellipsis: cols[i].number ? null : '…', textScaler: scaler)..layout(maxWidth: cols[i].number ? double.infinity : room);
      TextPainter? u;
      if (i < units.length && units[i].isNotEmpty) {
        u = _under[i] ??= TextPainter(text: TextSpan(text: units[i], style: small), textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…', textScaler: scaler)..layout(maxWidth: room);
      }
      final top = (size.height - t.height - (u?.height ?? 0)) / 2;
      if (cols[i].number && t.width > room) {
        // a total can be longer than any of its figures: set smaller, never cut
        final k = room / t.width;
        canvas.save();
        canvas.translate(left + 8, top + t.height * (1 - k) / 2);
        canvas.scale(k);
        t.paint(canvas, Offset.zero);
        canvas.restore();
      } else {
        t.paint(canvas, Offset(cols[i].number ? left + 8 + room - t.width : left + 8, top));
      }
      u?.paint(canvas, Offset(left + 8 + room - u.width, top + t.height));
      if (i == main && share != null && share! >= 0.03) {
        final right = left + 8 + room;
        canvas.drawRect(Rect.fromLTRB(right - room * share!.clamp(0.0, 1.0), size.height - 2, right, size.height), Paint()..color = ink);
      }
    }
  }

  @override
  bool shouldRepaint(_CellsPainter o) => !listEquals(o.texts, texts) || !listEquals(o.units, units) || !identical(o.widths, widths) || o.style != style || o.share != share || o.ink != ink || o.scaler != scaler;
}

/// The sheet as the scale bar of a drawing: a tick at every fold, the one in
/// view drawn heavy.
class _ScalePainter extends CustomPainter {
  final ScrollController side;
  final int folds;
  final Color line, ink;
  _ScalePainter(this.side, this.folds, this.line, this.ink) : super(repaint: side);

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()..color = line.withValues(alpha: 0.5)..strokeWidth = 1;
    final y = size.height - 0.5, w = size.width / folds;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), base);
    if (folds < 2) return;
    for (var i = 1; i < folds; i++) { canvas.drawLine(Offset(i * w, y - 5), Offset(i * w, y), base); }
    canvas.drawRect(Rect.fromLTWH((side.hasClients ? side.offset : 0) / folds, size.height - 2.5, w, 2.5), Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_ScalePainter o) => o.line != line || o.ink != ink || o.folds != folds;
}
