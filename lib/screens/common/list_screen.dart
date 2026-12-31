import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/offline_store.dart';
import '../../services/pins.dart';
import '../../services/record_changes.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import '../../widgets/edox.dart';
import '../entry/record_actions.dart';
import 'detail_screen.dart';
import 'period_filter.dart';
import 'record_pins.dart';
import 'session.dart';

/// Header line under a module's name: the project it is showing.
String? projectLine(ErpModule m) {
  final p = ApiService.instance.currentProject;
  return m.projectScoped && p != null ? '${p['projectCode']}, ${p['projectName'] ?? ''}' : null;
}

/// Records of one module.
class ListScreen extends StatelessWidget {
  final ErpModule module;
  const ListScreen({super.key, required this.module});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: module.title, subtitle: projectLine(module), actions: [PinAction(module)]),
        floatingActionButton: canAddRecord(module)
            ? FloatingActionButton.extended(
                onPressed: () => openEntryForm(context, module),
                icon: const Icon(Icons.add),
                label: Text('New ${module.title}'),
              )
            : null,
        body: ModuleListBody(module: module),
      );
}

/// The list itself (also used inside tabs).
///
/// Loads 40 rows at a time and fetches the next page before the end is
/// reached. Searching or filtering needs every row, so the full list is
/// fetched once, the first time it is needed.
class ModuleListBody extends StatefulWidget {
  final ErpModule module;
  const ModuleListBody({super.key, required this.module});
  @override
  State<ModuleListBody> createState() => _ModuleListBodyState();
}

class _ModuleListBodyState extends State<ModuleListBody> with AutomaticKeepAliveClientMixin {
  static const _pageSize = 40;

  /// Fetch the next page this far before the end: about two screens and a half,
  /// so that it is there before the reader is.
  static const _ahead = 2200.0;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  List<RowInfo> _rows = [];
  List<RowInfo> _shown = [];
  List<String> _statuses = [];
  final _seen = <Object>{};

  bool _loading = true, _more = false, _hasNext = false, _complete = false, _loadingAll = false;
  String? _error, _moreError;
  int _page = 0;
  int? _total;
  int _gen = 0; // ignore answers of an older load
  String _q = '';
  String? _status;
  DateTime? _savedAt;
  bool _byMonth = false;
  late _Sort? _sort = _sorts[m.key]; // null = the order the ERP sends
  static final _sorts = <String, _Sort>{}; // the order chosen for each list, until the app closes

  // what the last search went through: typing on only narrows it
  List<RowInfo>? _hitsOf;
  List<RowInfo> _hits = const [];
  String _hitsFor = '';
  int _hitsRows = 0;
  Period? _period;
  bool _dated = false; // the records carry a date
  bool _refreshing = false; // saved rows are on screen, fresh ones are on the way
  List<String> _words = const [];

  ErpModule get m => widget.module;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _reload();
    NetworkStatus.instance.backOnline.addListener(_reload);
    RecordChanges.of(m.key).addListener(_reload);
    RecordPins.instance.addListener(_onPins);
  }

  @override
  void dispose() {
    NetworkStatus.instance.backOnline.removeListener(_reload);
    RecordChanges.of(m.key).removeListener(_reload);
    RecordPins.instance.removeListener(_onPins);
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Pinned records stand on top of the plain list. While searching, filtering
  /// or sorting every record is simply in its place.
  List<RecordPin> _pins = const [];
  void _onPins() { if (mounted) setState(_refilter); }

  // ── loading ──────────────────────────────────────────────────────────────

  Future<void> _reload() async {
    final gen = ++_gen;
    setState(() { _error = null; _moreError = null; _more = false; _loadingAll = false; if (_rows.isEmpty) _loading = true; });
    if (_rows.isEmpty) unawaited(_showSaved(gen));
    try {
      final p = await ApiService.instance
          .getPage(m.endpoint!, params: m.params, projectScoped: m.projectScoped, page: 1, limit: _pageSize);
      if (!mounted || gen != _gen) return;
      _refreshing = false;
      _cells.clear();
      _rows = [];
      _seen.clear();
      _add(RecordUtils.extractList(p.data));
      setState(() {
        _page = 1;
        _hasNext = p.hasNext;
        _complete = !p.hasNext;
        _total = p.total ?? (p.hasNext ? null : _rows.length);
        _savedAt = p.savedAt;
        _loading = false;
        _refilter();
      });
      if (_needsAll && !_complete) _loadAll();
      _fillScreen();
    } on ApiException catch (e) {
      if (gen != _gen || !mounted) return;
      if (e.code == 401) return handleSessionExpired(context);
      setState(() {
        if (e.code == 403) { _rows = []; _seen.clear(); } // the right was taken away: hide the saved rows too
        _error = e.message;
        _loading = _refreshing = false;
        _refilter();
      });
    } catch (e) {
      if (gen == _gen && mounted) setState(() { _error = '$e'; _loading = _refreshing = false; });
    }
  }

  /// The rows saved on the phone, at once, until the fresh ones arrive.
  Future<void> _showSaved(int gen) async {
    final p = await ApiService.instance.savedPage(m.endpoint!, params: m.params, projectScoped: m.projectScoped, limit: _pageSize);
    if (p == null || !mounted || gen != _gen || !_loading) return;
    final rows = RecordUtils.extractList(p.data);
    if (rows.isEmpty) return;
    setState(() {
      _add(rows);
      _total = p.total;
      _savedAt = p.savedAt;
      _loading = false;
      _refreshing = true;
      _hasNext = false; // more pages only after the fresh first page
      _refilter();
    });
  }

  Future<void> _next() async {
    if (_more || !_hasNext || _loading || _refreshing || _needsAll || _moreError != null) return;
    final gen = _gen;
    _more = true; // the footer already shows it: no rebuild while the list is moving
    try {
      final p = await ApiService.instance
          .getPage(m.endpoint!, params: m.params, projectScoped: m.projectScoped, page: _page + 1, limit: _pageSize);
      if (!mounted || gen != _gen) return;
      final fresh = await _prepare([for (final r in RecordUtils.extractList(p.data)) if (r[m.idKey] == null || !_seen.contains(r[m.idKey])) r], gen, keep: true);
      if (fresh == null || !mounted || gen != _gen) return;
      setState(() {
        _rows.addAll(fresh);
        _page++;
        _more = false;
        _hasNext = p.hasNext;
        _complete = !p.hasNext;
        _total = p.total ?? _total;
        _refilter();
      });
      _fillScreen();
    } catch (e) {
      if (mounted && gen == _gen) setState(() { _more = false; _moreError = '$e'; });
    }
  }

  /// Everything at once, for search and filters.
  Future<void> _loadAll() async {
    if (_complete || _loadingAll || _refreshing) return; // a refresh calls this again when it is done
    final gen = _gen;
    setState(() => _loadingAll = true);
    try {
      final d = await ApiService.instance.get(m.endpoint!, params: m.params, projectScoped: m.projectScoped);
      final rows = await _prepare(RecordUtils.extractList(d), gen);
      if (rows == null || !mounted || gen != _gen) return;
      setState(() {
        _rows = rows;
        _complete = true;
        _hasNext = false;
        _total = _rows.length;
        _loadingAll = false;
        _refilter();
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() => _loadingAll = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Searching only the ${_rows.length} loaded records. $e')));
    }
  }

  /// Thousands of records are made searchable a few at a time, so the screen
  /// keeps moving on a slow phone. null when a newer load took over.
  Future<List<RowInfo>?> _prepare(List<Map<String, dynamic>> list, int gen, {bool keep = false}) async {
    final out = <RowInfo>[];
    final seen = <Object>{};
    final slice = Stopwatch()..start();
    for (final r in list) {
      final id = r[m.idKey];
      if (id != null && !seen.add(id as Object)) continue;
      out.add(keep ? RowInfo(r, m) : (RowInfo(r, m)..haystack)); // a page: searchable when somebody searches
      if (slice.elapsedMilliseconds < 4) continue;
      await Future<void>.delayed(const Duration(milliseconds: 1)); // let a frame through
      if (!mounted || gen != _gen) return null;
      slice.reset();
    }
    if (!keep) _seen.clear();
    _seen.addAll(seen);
    return out;
  }

  void _add(List<Map<String, dynamic>> list) {
    for (final r in list) {
      final id = r[m.idKey];
      // a record added on the server meanwhile shifts the pages: never show one twice
      if (id != null && !_seen.add(id as Object)) continue;
      _rows.add(RowInfo(r, m));
    }
  }

  void _fillScreen() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients && _scroll.position.extentAfter < _ahead) _next();
      });

  /// Filters follow the life of a document, not the alphabet.
  static const _order = ['draft', 'submitted', 'pending', 'open', 'active', 'approved', 'completed', 'reback', 'rejected', 'cancelled'];

  // ── search and filter ────────────────────────────────────────────────────

  bool get _filtering => _q.isNotEmpty || _status != null || _period != null;

  /// Searching, filtering and sorting only make sense over every record.
  bool get _needsAll => _filtering || _sort != null;

  void _refilter() {
    _words = SearchScope.split(_q);
    final same = identical(_hitsOf, _rows) && _hitsRows == _rows.length;
    if (!same || !_q.startsWith(_hitsFor)) _hits = _rows;
    if (_words.isNotEmpty) _hits = [for (final r in _hits) if (_words.every(r.haystack.contains)) r];
    _hitsOf = _rows;
    _hitsRows = _rows.length;
    _hitsFor = _q;
    _shown = _status == null && _period == null
        ? _hits
        : [for (final r in _hits) if ((_status == null || r.status == _status) && (_period == null || _period!.has(r.date))) r];
    if (_sort != null) _shown = _sort!.apply(_shown);
    _pins = _needsAll ? const [] : RecordPins.instance.ofModule(m.key, ApiService.instance.projectCode);
    if (_pins.isNotEmpty) _shown = [for (final r in _shown) if (!RecordPins.instance.has(m.key, r.record[m.idKey])) r];
    if (same && _statuses.isNotEmpty) return _months();
    _dated = _rows.any((r) => r.date != null);
    int rank(String s) { final i = _order.indexWhere(s.toLowerCase().startsWith); return i < 0 ? _order.length : i; }
    _statuses = ({for (final r in _rows) if (r.status != null) r.status!}).toList()
      ..sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : a.compareTo(b));
    if (_status != null && !_statuses.contains(_status)) _statuses.add(_status!);
    _months();
  }

  void _months() {
    // Month headings only when the list really runs newest to oldest.
    _byMonth = _shown.length > 4;
    DateTime? last;
    for (final r in _shown) {
      final d = r.date;
      if (d == null || (last != null && (d.year * 12 + d.month) > (last.year * 12 + last.month))) {
        _byMonth = false;
        break;
      }
      last = d;
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      setState(() { _q = v.trim().toLowerCase(); _refilter(); });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      if (_needsAll) _loadAll();
    });
  }

  void _onStatus(String? s) {
    setState(() { _status = s; _refilter(); });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (_needsAll) _loadAll();
  }

  void _clear() {
    _debounce?.cancel();
    _search.clear();
    setState(() { _q = ''; _status = null; _period = null; _refilter(); });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _pickPeriod() async {
    FocusScope.of(context).unfocus();
    final p = await pickPeriod(context, _period, _complete ? [for (final r in _rows) r.date] : null);
    if (p == null || !mounted) return;
    setState(() { _period = p.$1; _refilter(); });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (_needsAll) _loadAll();
  }

  Future<void> _pickSort() async {
    FocusScope.of(context).unfocus();
    final options = [
      if (_rows.any((r) => r.date != null)) ...[_Sort.newest, _Sort.oldest],
      if (_rows.any((r) => r.value != null)) ...[_Sort.high, _Sort.low],
      _Sort.name,
    ];
    final picked = await showModalBottomSheet<(_Sort?,)>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SheetHandle(),
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text('Sort by', style: AppText.heading)),
          for (final o in [null, ...options])
            ListTile(
              title: Text(o?.label ?? 'Usual order'),
              trailing: o == _sort ? Icon(Icons.check, color: AppColors.accent) : null,
              onTap: () => Navigator.pop(c, (o,)),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _sort = picked.$1;
      _sort == null ? _sorts.remove(m.key) : _sorts[m.key] = _sort!;
      _refilter();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (_needsAll) _loadAll();
  }

  // ── build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_error != null && _rows.isEmpty) return LoadFailed(what: m.title, message: _error, onRetry: _reload);
    final searchable = _loading || _rows.length > 5 || _filtering;
    return Column(children: [
      if (searchable)
        Material(
          color: AppColors.bgCard,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
              child: Row(children: [
                Expanded(
                  child: SearchField(
                    controller: _search,
                    hint: _total == null || _loading ? 'Search ${m.title}' : 'Search $_total record${_total == 1 ? '' : 's'}',
                    onChanged: _onSearch,
                    busy: _loadingAll,
                  ),
                ),
                if (_dated)
                  IconButton(
                    tooltip: 'Dates',
                    visualDensity: VisualDensity.compact,
                    onPressed: _loading ? null : _pickPeriod,
                    icon: Badge(isLabelVisible: _period != null, smallSize: 7, backgroundColor: AppColors.accent, child: Icon(Icons.calendar_today_outlined, size: 20, color: _period == null ? AppColors.textSecondary : AppColors.accent)),
                  ),
                IconButton(
                  tooltip: 'Sort',
                  visualDensity: VisualDensity.compact,
                  onPressed: _loading ? null : _pickSort,
                  icon: Badge(isLabelVisible: _sort != null, smallSize: 7, backgroundColor: AppColors.accent, child: Icon(Icons.swap_vert, color: _sort == null ? AppColors.textSecondary : AppColors.accent)),
                ),
              ]),
            ),
            if (_statuses.length > 1) FilterStrip(options: _statuses, selected: _status, onChanged: _onStatus),
            if (_needsAll && !_loading)
              _ResultLine(
                text: [
                  if (_loadingAll) 'Searching all records' else if (_filtering) '${_shown.length} of ${_total ?? _rows.length}',
                  if (_period != null) _period!.label,
                  if (_sort != null) _sort!.label,
                ].join(', '),
                onClear: _filtering ? _clear : null,
              ),
            Divider(height: 1, color: AppColors.divider),
          ]),
        ),
      if (_savedAt != null && !_refreshing) SavedCopyNote(savedAt: _savedAt!),
      Expanded(
        child: Stack(children: [
          FadeIn(
            when: !_loading,
            before: const SkeletonRows(rows: 12),
            child: () => SearchScope(words: _words, child: _list()),
          ),
          // over the list, so it does not push the rows when it comes and goes
          if (_refreshing) const Positioned(left: 0, right: 0, top: 0, child: LinearProgressIndicator(minHeight: 2)),
        ]),
      ),
    ]);
  }

  Widget _list() {
    if (_shown.isEmpty && _pins.isEmpty) {
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(children: [
          const SizedBox(height: 60),
          _loadingAll
              ? const Padding(padding: EdgeInsets.all(32), child: EdoxLoader())
              : EmptyState(
                  icon: _filtering ? Icons.search_off_outlined : Icons.inbox_outlined,
                  title: _filtering ? 'No matching records' : 'No records yet',
                  message: _filtering
                      ? _period != null && _q.isEmpty ? 'Nothing dated ${_period!.label}. Choose other dates.' : 'Check the spelling, or clear the search and filters.'
                      : canAddRecord(m) ? 'Tap New ${m.title} to enter the first one.' : m.projectScoped ? 'Nothing has been entered for this project.' : null,
                ),
          if (_filtering && !_loadingAll) Center(child: TextButton(onPressed: _clear, child: const Text('Show all records'))),
        ]),
      );
    }
    // built rows stay valid for one theme, search and order
    final now = (AppColors.palette.id, _words.join(' '), _sort, _status, _period, _byMonth, _pins.length, MediaQuery.textScalerOf(context));
    if (_cellsFor != now) {
      _cellsFor = now;
      _cells.clear();
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < _ahead) _next();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: _reload,
        child: Scrollbar(
          controller: _scroll,
          child: ListView.builder(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: _pins.length + _shown.length + 1,
            itemBuilder: (context, n) {
              if (n < _pins.length) return PinnedRecordRow(_pins[n], key: ValueKey(_pins[n].key), showModule: false);
              final i = n - _pins.length;
              if (i == _shown.length) return _footer();
              final r = _shown[i];
              return _cells[r] ??= _cell(context, r, i);
            },
          ),
        ),
      ),
    );
  }

  /// Rows already built. Handing the same widget back tells Flutter there is
  /// nothing to do, so a new page only costs its own rows.
  final _cells = <RowInfo, Widget>{};
  Object? _cellsFor;

  Widget _cell(BuildContext context, RowInfo r, int i) {
              final head = _byMonth && (i == 0 || _shown[i - 1].date!.month != r.date!.month || _shown[i - 1].date!.year != r.date!.year);
              final row = RecordRow(info: r, foundIn: _words.isEmpty ? null : r.hiddenMatch(_words), onTap: () => _open(r), onHold: () => _hold(r));
              return head ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [MonthHeading(r.date!), row]) : row;
  }

  void _hold(RowInfo r) {
    final p = pinFor(m, r.record, r);
    if (p != null) showRecordMenu(context, p, () => _open(r));
  }

  void _open(RowInfo r) => Navigator.push(context, MaterialPageRoute(
      // the words stay marked inside the record, so it is clear why it was found
      builder: (_) => SearchScope(words: _words, child: DetailScreen(module: m, record: r.record))));

  Widget _footer() {
    if (_moreError != null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: TextButton.icon(
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Couldn\'t load more. Try again'),
            onPressed: () { setState(() => _moreError = null); _next(); },
          ),
        ),
      );
    }
    final busy = !_needsAll && _hasNext;
    return SizedBox(
      height: 64 + MediaQuery.paddingOf(context).bottom,
      child: Center(
        child: busy
            ? const EdoxLoader(size: 30)
            : Text(_shown.length + _pins.length == 1 ? '1 record' : '${_shown.length + _pins.length} records', style: AppText.meta),
      ),
    );
  }
}

enum _Sort {
  newest('Newest first'), oldest('Oldest first'), high('Highest amount'), low('Lowest amount'), name('Name A to Z');
  final String label;
  const _Sort(this.label);

  /// Rows without a date or amount go last. Equal rows keep their order.
  List<RowInfo> apply(List<RowInfo> rows) {
    Comparable? key(RowInfo r) => (switch (this) {
          newest || oldest => r.date,
          high || low => r.value,
          name => r.title.toLowerCase(),
        }) as Comparable?;
    final down = this == newest || this == high;
    final all = [for (final (i, r) in rows.indexed) (key(r), i, r)];
    all.sort((a, b) {
      final x = a.$1, y = b.$1;
      final c = x == null || y == null ? (x == null ? 1 : 0) - (y == null ? 1 : 0) : (down ? y.compareTo(x) : x.compareTo(y));
      return c != 0 ? c : a.$2 - b.$2;
    });
    return [for (final e in all) e.$3];
  }
}

/// "12 of 340 match" under the search box.
class _ResultLine extends StatelessWidget {
  final String text;
  final VoidCallback? onClear;
  const _ResultLine({required this.text, this.onClear});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 36,
        child: Padding(
          padding: const EdgeInsets.only(left: 16, right: 4),
          child: Row(children: [
            Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.meta)),
            if (onClear != null)
              TextButton(
                onPressed: onClear,
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12), minimumSize: const Size(48, 36)),
                child: const Text('Clear'),
              ),
          ]),
        ),
      );
}

class MonthHeading extends StatelessWidget {
  final DateTime month;
  const MonthHeading(this.month, {super.key});
  static final _f = DateFormat('MMMM yyyy');
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Text(_f.format(month), style: AppText.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
      );
}

/// One record: what it is on the left, how much and where it stands on the right.
class RecordRow extends StatelessWidget {
  final RowInfo info;

  /// Searching: the field that matched, when the row itself does not show it.
  final String? foundIn;
  final VoidCallback? onTap, onHold;
  const RecordRow({super.key, required this.info, this.foundIn, this.onTap, this.onHold});

  /// Amount over status on the right and no second line on the left: the facts
  /// fill that gap.
  bool get _beside => info.subtitle == null && info.amount != null && info.status != null;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.bgCard,
        child: InkWell(
          onTap: onTap,
          onLongPress: onHold,
          child: Container(
            margin: const EdgeInsets.only(left: 16),
            padding: const EdgeInsets.fromLTRB(0, 12, 16, 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    HText(info.title, maxLines: 2, style: AppText.title),
                    if (info.subtitle != null)
                      Padding(padding: const EdgeInsets.only(top: 2), child: HText(info.subtitle!, maxLines: 2, style: AppText.sub))
                    else if (_beside && info.meta != null)
                      Padding(padding: const EdgeInsets.only(top: 3), child: HText(info.meta!, maxLines: 2, style: AppText.meta)),
                  ]),
                ),
                const SizedBox(width: 12),
                RightSide(children: [
                  if (info.amount != null)
                    HText(info.amount!, maxLines: 1, style: AppText.amount.copyWith(color: info.negative ? AppColors.danger : null)),
                  if (info.status != null)
                    Padding(padding: EdgeInsets.only(top: info.amount != null ? 4 : 2), child: StatusBadge(info.status!)),
                  if (info.amount == null && info.status == null) Icon(Icons.chevron_right, size: 20, color: AppColors.textMuted),
                ]),
              ]),
              // the small facts have the whole width, so they are not cut short
              if (!_beside && info.meta != null)
                Padding(padding: const EdgeInsets.only(top: 3), child: HText(info.meta!, maxLines: 2, style: AppText.meta)),
              if (foundIn != null)
                Padding(padding: const EdgeInsets.only(top: 3), child: HText(foundIn!, maxLines: 2, style: AppText.meta.copyWith(color: AppColors.textSecondary))),
            ]),
          ),
        ),
      );
}
