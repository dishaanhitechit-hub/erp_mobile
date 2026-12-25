import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/access_control.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/offline_store.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_styles.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import '../common/module_router.dart';
import '../common/remote_view.dart';
import '../native/trace_screens.dart';

/// Finds modules as you type, then vendors, items, assets and documents by
/// name, code or number.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  /// The search box of Home grows into this page while the results fade in.
  static Route<void> route() => PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => const Scaffold(body: SearchScreen()),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
      );

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _c = TextEditingController();
  String _q = '';
  Timer? _t;
  int _gen = 0;
  bool _busy = false;
  Map<String, List<Map<String, dynamic>>> _found = {};

  static const _kinds = {'vendor': 'Vendors', 'item': 'Items', 'asset': 'Assets'};

  @override
  void initState() {
    super.initState();
    RecentSearches.instance.load();
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  void _type(String v) {
    _t?.cancel();
    final gen = ++_gen;
    final q = v.trim().toLowerCase();
    // one letter finds half the ERP: only modules until there are two
    final ask = q.length >= 2;
    setState(() { _q = q; _busy = ask; if (!ask) _found = {}; });
    if (!ask) return;
    _t = Timer(const Duration(milliseconds: 350), () async {
      final docs = moduleByKey('traceability_workbench')?.canView ?? false;
      final r = await Future.wait([
        for (final k in _kinds.keys) quickSearch(k, q),
        if (docs && q.length >= 3) findDocuments(q),
      ]);
      if (!mounted || gen != _gen) return;
      setState(() {
        _busy = false;
        _found = {for (final (i, k) in _kinds.keys.indexed) k: r[i], if (r.length > _kinds.length) 'doc': r.last};
      });
    });
  }

  void _use(String q) {
    _c.value = TextEditingValue(text: q, selection: TextSelection.collapsed(offset: q.length));
    _type(q);
  }

  void _open(Widget screen) {
    RecentSearches.instance.add(_c.text);
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: Listenable.merge([ApiService.instance, RecentSearches.instance, ApprovalAccess.changed]), builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final words = SearchScope.split(_q);
    final hits = [
      for (final s in visibleSections)
        for (final g in s.groups)
          for (final m in g.modules)
            if (m.canView && words.every('${m.title} ${g.title} ${s.title} ${m.views.map((v) => v.title).join(' ')}'.toLowerCase().contains)) (s, g, m),
    ];
    // "gr" → GRN first, then titles containing it, then whole sections
    int rank(ErpModule m) {
      final t = m.title.toLowerCase();
      final r = t.startsWith(_q) || t.split(' ').any((w) => w.startsWith(_q)) ? 0 : t.contains(_q) ? 1 : 2;
      return m.available ? r : r + 3;
    }
    if (_q.isNotEmpty) hits.sort((a, b) => rank(a.$3) - rank(b.$3));
    final records = _found.values.any((l) => l.isNotEmpty);
    final recent = RecentSearches.instance.value;
    final offline = !NetworkStatus.instance.online;
    return Column(children: [
      ColoredBox(
        color: AppColors.header,
        child: Padding(
          padding: EdgeInsets.fromLTRB(4, MediaQuery.paddingOf(context).top + 7, 16, 7),
          child: Row(children: [
            IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.maybePop(context)),
            Expanded(
              child: Hero(
                tag: 'erp-search',
                child: Material(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(8),
                  child: SearchField(
                    controller: _c, hint: 'Search the whole ERP', autofocus: true, busy: _busy, onChanged: _type,
                    onSubmitted: (_) => RecentSearches.instance.add(_c.text),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
      Expanded(
        child: SearchScope(
          words: words,
          child: hits.isEmpty && !records
              ? _busy
                  ? const SizedBox.shrink()
                  : EmptyState(
                      icon: offline ? Icons.cloud_off_outlined : Icons.search_off_outlined,
                      title: 'Nothing found for "${_c.text.trim()}"',
                      message: offline ? 'You are offline, so only modules can be searched.' : 'Try a module, a vendor or item name, or a document number.',
                    )
              : CustomScrollView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, slivers: [
                  if (_q.isEmpty && recent.isNotEmpty) ...[
                    SliverToBoxAdapter(child: Material(color: AppColors.bgCard, child: SectionHeading('Recent searches', actionLabel: 'Clear', onAction: RecentSearches.instance.clear))),
                    SliverList.builder(
                      itemCount: recent.length,
                      itemBuilder: (_, i) => InfoRow(recent[i], leading: Icon(Icons.history, size: 20, color: AppColors.textMuted), onTap: () => _use(recent[i])),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 8)),
                  ],
                  ...rowSection(_q.isEmpty ? 'All modules' : 'Modules', [
                    for (final (s, g, m) in _q.isEmpty ? hits : hits.take(records ? 5 : 12))
                      InfoRow(m.title,
                          sub: g.title == s.title ? s.title : '${s.title}, ${g.title}',
                          status: m.available ? null : 'Coming soon',
                          leading: Icon(styled(m.icon), size: 22, color: m.available ? sectionColor(m.section) : AppColors.textMuted),
                          onTap: () {
                            if (_q.isNotEmpty) RecentSearches.instance.add(_c.text);
                            openModule(context, m);
                          }),
                  ]),
                  for (final k in _kinds.entries)
                    ...rowSection(k.value, [
                      for (final r in _found[k.key] ?? const <Map<String, dynamic>>[])
                        InfoRow(txt(r['name']), sub: txt(r['code'], ''),
                            onTap: () => _open(SubjectScreen(kind: '${r['kind'] ?? k.key}', id: r['id'], name: txt(r['name'])))),
                    ]),
                  ...rowSection('Documents', [
                    for (final r in _found['doc'] ?? const <Map<String, dynamic>>[])
                      InfoRow(txt(r['docNo']),
                          sub: [r['typeLabel'], r['itemName'], r['party'], if (r['date'] != null) RecordUtils.format('date', '${r['date']}'.split('T').first).replaceAll(' ', '\u00A0')]
                              .where((x) => x != null && '$x'.isNotEmpty).join(', '),
                          status: r['status']?.toString().replaceAll('_', ' '),
                          onTap: () => _open(TraceFlowScreen(type: '${r['docType']}', id: r['docId'], title: txt(r['docNo'])))),
                  ]),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ]),
        ),
      ),
    ]);
  }
}

/// The last few searches, newest first. Kept on the phone, cleared on logout.
class RecentSearches extends ValueNotifier<List<String>> {
  RecentSearches._() : super(const []);
  static final instance = RecentSearches._();
  static const _key = 'recent_searches';

  Future<void> load() async {
    try {
      value = (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];
    } catch (_) {}
  }

  Future<void> add(String q) async {
    final t = q.trim();
    if (t.length < 2) return;
    await _set([t, ...value.where((x) => x.toLowerCase() != t.toLowerCase())].take(6).toList());
  }

  Future<void> clear() => _set(const []);

  Future<void> _set(List<String> l) async {
    value = l;
    try {
      await (await SharedPreferences.getInstance()).setStringList(_key, l);
    } catch (_) {}
  }
}
