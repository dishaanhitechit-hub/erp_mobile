import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../services/offline_store.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import 'session.dart';

/// Loads one endpoint and shows it: placeholder, error with retry, pull to
/// refresh and the offline copy are the same on every hand-built screen.
class RemoteView extends StatefulWidget {
  final String path;
  final Map<String, String>? params;
  final bool projectScoped;
  final String what;

  /// Loads again when this says so, e.g. after an approval further in.
  final Listenable? reloadOn;

  /// Slivers for the answer.
  final List<Widget> Function(BuildContext context, dynamic data) builder;
  const RemoteView({super.key, required this.path, this.params, this.projectScoped = false, required this.what, this.reloadOn, required this.builder});
  @override
  State<RemoteView> createState() => _RemoteViewState();
}

class _RemoteViewState extends State<RemoteView> with AutomaticKeepAliveClientMixin {
  dynamic _data;
  bool _loaded = false, _busy = false;
  String? _error;
  DateTime? _savedAt;
  int _gen = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
    NetworkStatus.instance.backOnline.addListener(_load);
    widget.reloadOn?.addListener(_load);
  }

  @override
  void dispose() {
    NetworkStatus.instance.backOnline.removeListener(_load);
    widget.reloadOn?.removeListener(_load);
    super.dispose();
  }

  @override
  void didUpdateWidget(RemoteView old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || '${old.params}' != '${widget.params}') _load();
  }

  /// What the phone has saved, at once, until the fresh answer arrives.
  Future<void> _showSaved(int gen) async {
    final s = await ApiService.instance.saved(widget.path, params: widget.params, projectScoped: widget.projectScoped);
    if (s == null || !mounted || gen != _gen || !_busy) return;
    setState(() { _data = s.data; _loaded = true; _savedAt = null; });
  }

  Future<void> _load() async {
    final gen = ++_gen;
    _busy = true;
    if (_loaded || _error != null) setState(() => _error = null);
    if (!_loaded) unawaited(_showSaved(gen));
    try {
      DateTime? saved;
      final d = await ApiService.instance.get(widget.path, params: widget.params, projectScoped: widget.projectScoped, onCached: (t) => saved = t);
      if (mounted && gen == _gen) setState(() { _data = d; _loaded = true; _busy = false; _savedAt = saved; });
    } on ApiException catch (e) {
      if (!mounted || gen != _gen) return;
      if (e.code == 401) return handleSessionExpired(context);
      setState(() { _error = e.message; _busy = false; });
    } catch (e) {
      if (mounted && gen == _gen) setState(() { _error = '$e'; _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_error != null) return LoadFailed(what: widget.what, message: _error, onRetry: _load);
    return FadeIn(when: _loaded, before: const SkeletonRows(rows: 12), child: _page);
  }

  Widget _page() {
    return RefreshIndicator(
      onRefresh: _load,
      child: Stack(children: [
        CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_savedAt != null) SliverToBoxAdapter(child: SavedCopyNote(savedAt: _savedAt!)),
          ...widget.builder(context, _data),
          SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
        ],
      ),
        if (_busy) const Positioned(left: 0, right: 0, top: 0, child: LinearProgressIndicator(minHeight: 2)),
      ]),
    );
  }
}

// ── Small pieces the hand-built screens share ────────────────────────────────

Map<String, dynamic> asMap(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : const {};
List<Map<String, dynamic>> asRows(dynamic v) => v is List ? RecordUtils.extractList(v) : const [];
String txt(dynamic v, [String none = '–']) => v == null || '$v'.trim().isEmpty ? none : RecordUtils.tidy('$v'.trim());
String money(dynamic v) => v is num ? RecordUtils.money(v) : '–';
String count(dynamic v) => v is num ? RecordUtils.number(v) : '–';
String day(dynamic v) => v == null || '$v'.isEmpty ? '–' : RecordUtils.format('date', '$v'.split('T').first);

/// A white section holding a [FigureStrip].
Widget figureSection(List<(String, String, Color?, VoidCallback?)> items, {String? title, int columns = 3}) => SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.bgCard,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (title != null) SectionHeading(title),
            if (title != null) Divider(height: 1, color: AppColors.divider),
            FigureStrip(items, columns: columns),
          ]),
        ),
      ),
    );

/// Heading and rows, built as you scroll. Hidden when there is nothing in it,
/// unless [empty] says what to show.
List<Widget> rowSection(String title, List<InfoRow> rows, {String? empty}) => [
      if (rows.isNotEmpty || empty != null) ...[
        if (title.isNotEmpty) SliverToBoxAdapter(child: Material(color: AppColors.bgCard, child: SectionHeading(title))),
        if (rows.isEmpty)
          SliverToBoxAdapter(
            child: Material(color: AppColors.bgCard, child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text(empty!, style: AppText.sub))),
          )
        else
          SliverList.builder(itemCount: rows.length, itemBuilder: (_, i) => rows[i]),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
      ],
    ];

/// Title and note on the left; value and status on the right.
class InfoRow extends StatelessWidget {
  final String title;
  final String? sub, value, status;
  final Color? valueColor;
  final VoidCallback? onTap;
  final double indent;
  final Widget? leading;
  const InfoRow(this.title, {super.key, this.sub, this.value, this.status, this.valueColor, this.onTap, this.indent = 0, this.leading});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.bgCard,
        child: InkWell(
          onTap: onTap,
          child: Container(
            margin: EdgeInsets.only(left: 16 + indent),
            padding: const EdgeInsets.fromLTRB(0, 11, 16, 11),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
            child: Row(children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  HText(title, maxLines: 2, style: AppText.title.copyWith(fontSize: 14.5, fontWeight: FontWeight.w500)),
                  if (sub != null && sub!.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 2), child: HText(sub!, maxLines: 2, style: AppText.meta)),
                ]),
              ),
              const SizedBox(width: 12),
              RightSide(children: [
                if (value != null) HText(value!, maxLines: 1, style: AppText.amount.copyWith(fontSize: 14, color: valueColor)),
                if (status != null) Padding(padding: EdgeInsets.only(top: value == null ? 0 : 3), child: StatusBadge(status!)),
              ]),
              if (onTap != null && value == null && status == null) Icon(Icons.chevron_right, size: 20, color: AppColors.textMuted),
            ]),
          ),
        ),
      );
}

String joinText(List<dynamic> parts) => [for (final p in parts) if (p != null && '$p'.trim().isNotEmpty) '$p'.trim()].join(', ');
