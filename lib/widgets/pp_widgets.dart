// Shared building blocks: header bar, full-width sections, module grid,
// search field, tabs, empty states.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/offline_store.dart';
import '../config/module_registry.dart';
import '../screens/common/module_router.dart';
import '../screens/entry/record_actions.dart';
import '../services/api_service.dart';
import '../services/pins.dart';
import '../theme/app_theme.dart';
import '../theme/icon_styles.dart';
import 'highlight.dart';

Color colorFor(int i) => AppColors.moduleColors[i % AppColors.moduleColors.length];

/// Each section of the ERP keeps one colour on Home, in Modules and in search.
Color sectionColor(String? section) {
  final i = allSections.indexWhere((s) => s.key == section);
  return i < 0 ? AppColors.accent : AppColors.sectionInk(i);
}

/// Steady colour for a person or party, from their name.
Color colorForName(String s) => colorFor(s.codeUnits.fold<int>(0, (a, b) => a + b));

// ── Header ───────────────────────────────────────────────────────────────────

/// Texture drawn faintly on the header: a drafting grid, or the preset's own.
class BlueprintPainter extends CustomPainter {
  final Color color;
  final Motif motif;
  const BlueprintPainter([this.color = const Color(0x14FFFFFF), this.motif = Motif.grid]);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final thin = <double>[], bold = <double>[];
    switch (motif) {
      case Motif.none:
        return;
      case Motif.grid:
        for (var i = 0, x = w; x > 0; i++, x -= 14) { (i % 5 == 0 ? bold : thin).addAll([x, 0, x, h]); }
        for (var i = 0, y = h; y > 0; i++, y -= 14) { (i % 5 == 0 ? bold : thin).addAll([0, y, w, y]); }
      case Motif.bricks:
        for (var r = 0, y = 0.0; y < h; r++, y += 14) {
          thin.addAll([0, y, w, y]);
          for (var x = r.isEven ? 0.0 : 18.0; x < w; x += 36) { thin.addAll([x, y, x, y + 14]); }
        }
      case Motif.hatch:
        for (var i = 0, x = -h; x < w; i++, x += 12) { (i % 6 == 0 ? bold : thin).addAll([x, h, x + h, 0]); }
      case Motif.dots:
        for (var r = 0, y = 7.0; y < h; r++, y += 14) {
          for (var x = r.isEven ? 7.0 : 14.0; x < w; x += 14) { bold.addAll([x, y, x + 0.1, y]); }
        }
      case Motif.waves || Motif.contours:
        final tall = motif == Motif.contours;
        for (var r = 0, y = 4.0; y < h + 20; r++, y += tall ? 13 : 11) {
          double f(double x) => tall ? y + math.sin(x / 61 + r * 0.35) * 9 + math.sin(x / 27 + r) * 3 : y + math.sin(x / 13 + (r.isEven ? 0 : math.pi)) * 2.6;
          final step = tall ? 12.0 : 6.5;
          for (var x = 0.0; x < w; x += step) { thin.addAll([x, f(x), x + step, f(x + step)]); }
        }
    }
    // two draw calls for the whole texture
    void draw(List<double> l, double width) {
      if (l.isNotEmpty) canvas.drawRawPoints(PointMode.lines, Float32List.fromList(l), Paint()..color = color..strokeWidth = width..strokeCap = motif == Motif.dots ? StrokeCap.round : StrokeCap.butt);
    }
    draw(thin, 0.6);
    draw(bold, motif == Motif.dots ? 2 : 1.4);
  }

  @override
  bool shouldRepaint(BlueprintPainter old) => old.color != color || old.motif != motif;
}

/// Solid header bar used by every inner screen.
class PPAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// What the bar says instead once [scrolled] turns true.
  final String? scrolledTitle, scrolledSubtitle;
  final ValueNotifier<bool>? scrolled;
  const PPAppBar({super.key, required this.title, this.subtitle, this.actions = const [], this.scrolledTitle, this.scrolledSubtitle, this.scrolled});

  static Widget _titles(String title, String? subtitle) => Column(
        key: ValueKey(title),
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 17.5, height: 1.25, fontWeight: FontWeight.w600)),
          if (subtitle != null && subtitle.isNotEmpty)
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xC4FFFFFF), fontSize: 12, height: 1.3)),
        ],
      );

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);
    return Material(
      color: AppColors.header,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(children: [
            if (canPop)
              IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.maybePop(context), // a form with unsaved entries asks first
              ),
            SizedBox(width: canPop ? 4 : 16),
            Expanded(
              child: scrolled == null
                  ? _titles(title, subtitle)
                  : ValueListenableBuilder(
                      valueListenable: scrolled!,
                      builder: (_, on, __) => AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        layoutBuilder: (now, old) => Stack(alignment: Alignment.centerLeft, children: [...old, if (now != null) now]),
                        child: on && scrolledTitle != null ? _titles(scrolledTitle!, scrolledSubtitle) : _titles(title, subtitle),
                      ),
                    ),
            ),
            ...actions,
            const SizedBox(width: 4),
          ]),
        ),
      ),
    );
  }
}

/// White tab strip under the header.
class PPTabs extends StatelessWidget implements PreferredSizeWidget {
  final List<String> labels;
  final TabController? controller;
  const PPTabs(this.labels, {super.key, this.controller});

  @override
  Size get preferredSize => const Size.fromHeight(46);

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.bgCard,
        child: TabBar(
          controller: controller,
          isScrollable: labels.length > 3,
          tabAlignment: labels.length > 3 ? TabAlignment.start : TabAlignment.fill,
          tabs: [for (final l in labels) Tab(height: 45, text: l)],
        ),
      );
}

// ── Sections ─────────────────────────────────────────────────────────────────

/// Full-width section with a heading and an optional text action. Sections are
/// separated by the grey band showing through the 8 px gap.
class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;

  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.actionLabel,
    this.onAction,
    this.margin = const EdgeInsets.only(bottom: 8),
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 12),
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: Material(
          color: AppColors.bgCard,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeading(title, actionLabel: actionLabel, onAction: onAction),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      );
}

class SectionHeading extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  const SectionHeading(this.title, {super.key, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 48,
        child: Row(children: [
          const SizedBox(width: 16),
          Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.heading.copyWith(fontSize: 16))),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16), textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              child: Text(actionLabel!),
            ),
        ]),
      );
}

/// Hairline that starts at the text, not at the screen edge.
class RowLine extends StatelessWidget {
  final double indent;
  const RowLine({super.key, this.indent = 16});
  @override
  Widget build(BuildContext context) => Divider(height: 1, thickness: 1, indent: indent, color: AppColors.divider);
}

// ── Modules ──────────────────────────────────────────────────────────────────

/// One icon and label. No box behind the icon.
class ModuleTile extends StatelessWidget {
  final ErpModule module;
  const ModuleTile({super.key, required this.module});

  /// A word too long for a third of a small screen ("Reconciliation").
  static final _long = RegExp(r'\S{13,}');

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => openModule(context, module),
        onLongPress: () => showModuleMenu(context, module),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ValueListenableBuilder(
              valueListenable: Pins.modules,
              builder: (_, __, icon) => Pins.modules.has(module.key)
                  ? Stack(clipBehavior: Clip.none, children: [
                      icon!,
                      Positioned(right: -11, top: -5, child: Icon(Icons.push_pin, size: 12, color: AppColors.textMuted)),
                    ])
                  : icon!,
              child: Icon(styled(module.icon), color: module.available ? sectionColor(module.section) : AppColors.textMuted, size: 28),
            ),
            const SizedBox(height: 8),
            Text(module.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: module.available ? AppColors.textPrimary : AppColors.textMuted, 
                    fontSize: _long.hasMatch(module.title) ? 10.5 : 12, fontWeight: FontWeight.w500, height: 1.25)),
            if (!module.available)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Coming soon', textAlign: TextAlign.center, style: TextStyle(color: AppColors.warning, fontSize: 11, fontWeight: FontWeight.w500, height: 1.25)),
              ),
          ]),
        ),
      );
}

/// Pins or unpins, and says so with a way back.
Future<void> togglePin(BuildContext context, Pins pins, String id, String name, String where) async {
  final messenger = ScaffoldMessenger.of(context);
  HapticFeedback.selectionClick();
  final was = pins.has(id);
  final ok = await pins.toggle(id);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 3),
      content: Text(!ok ? 'You can pin up to ${Pins.most}. Unpin one first.' : was ? '$name unpinned' : '$name pinned to $where'),
      action: ok ? SnackBarAction(label: 'Undo', onPressed: () => pins.toggle(id)) : null,
    ));
}

/// Press and hold on a module.
Future<void> showModuleMenu(BuildContext context, ErpModule m) async {
  HapticFeedback.mediumImpact();
  final pinned = Pins.modules.has(m.key);
  final pick = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: [
            Icon(styled(m.icon), color: sectionColor(m.section), size: 24),
            const SizedBox(width: 12),
            Expanded(child: Text(m.title, style: AppText.heading)),
          ]),
        ),
        ListTile(
          leading: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined, color: AppColors.accent),
          title: Text(pinned ? 'Unpin from Home' : 'Pin to Home'),
          onTap: () => Navigator.pop(c, 'pin'),
        ),
        if (canAddRecord(m)) ListTile(leading: Icon(Icons.add, color: AppColors.accent), title: Text('New ${m.title}'), onTap: () => Navigator.pop(c, 'new')),
        ListTile(leading: Icon(Icons.open_in_new, color: AppColors.accent), title: const Text('Open'), onTap: () => Navigator.pop(c, 'open')),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (!context.mounted) return;
  if (pick == 'pin') await togglePin(context, Pins.modules, m.key, m.title, 'Home');
  if (pick == 'open' && context.mounted) await openModule(context, m);
  if (pick == 'new' && context.mounted) await openEntryForm(context, m);
}

/// Pin in the header of a module's page.
class PinAction extends StatelessWidget {
  final ErpModule module;
  const PinAction(this.module, {super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Pins.modules,
        builder: (context, _, __) {
          final on = Pins.modules.has(module.key);
          return IconButton(
            tooltip: on ? 'Unpin from Home' : 'Pin to Home',
            icon: Icon(on ? Icons.push_pin : Icons.push_pin_outlined, color: Colors.white, size: 21),
            onPressed: () => togglePin(context, Pins.modules, module.key, module.title, 'Home'),
          );
        },
      );
}

/// Module tiles, four across.
class ModuleGrid extends StatelessWidget {
  final List<ErpModule> modules;
  final int columns;
  const ModuleGrid({super.key, required this.modules, this.columns = 4});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var r = 0; r < modules.length; r += columns)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var c = 0; c < columns; c++)
              Expanded(child: r + c < modules.length ? ModuleTile(module: modules[r + c]) : const SizedBox()),
          ]),
      ]);
}

// ── Inputs ───────────────────────────────────────────────────────────────────

class SearchField extends StatefulWidget {
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final bool busy;
  const SearchField({super.key, this.controller, required this.hint, required this.onChanged, this.onSubmitted, this.autofocus = false, this.busy = false});
  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  TextEditingController? _own;
  TextEditingController get _c => widget.controller ?? (_own ??= TextEditingController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 42,
        child: TextField(
          controller: _c,
          autofocus: widget.autofocus,
          autocorrect: false,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          textInputAction: TextInputAction.search,
          style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5),
          decoration: InputDecoration(
            hintText: widget.hint,
            contentPadding: EdgeInsets.zero,
            prefixIcon: widget.busy
                ? const Padding(padding: EdgeInsets.all(13), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                : Icon(Icons.search, color: AppColors.textMuted, size: 21),
            suffixIcon: ValueListenableBuilder(
              valueListenable: _c,
              builder: (_, v, __) => v.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: 'Clear',
                      icon: Icon(Icons.close, size: 18, color: AppColors.textMuted),
                      onPressed: () { _c.clear(); widget.onChanged(''); },
                    ),
            ),
          ),
        ),
      );
}

/// Row of single-choice filters.
class FilterStrip extends StatelessWidget {
  final List<String> options;
  final String? selected; // null = All
  final ValueChanged<String?> onChanged;
  const FilterStrip({super.key, required this.options, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final all = [null, ...options];
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        itemCount: all.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final o = all[i];
          final on = o == selected;
          return Semantics(
            button: true,
            selected: on,
            child: Material(
              color: on ? AppColors.accent : AppColors.bgCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
                side: BorderSide(color: on ? AppColors.accent : AppColors.divider),
              ),
              child: InkWell(
                customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                onTap: () => onChanged(o),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Center(
                    child: Text(o ?? 'All',
                        style: TextStyle(color: on ? AppColors.onAccent : AppColors.textSecondary, fontSize: 13, fontWeight: on ? FontWeight.w600 : FontWeight.w500)),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 10),
          width: 36, height: 4,
          decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2)),
        ),
      );
}

// ── States ───────────────────────────────────────────────────────────────────

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(40, 32, 40, 32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 44, color: AppColors.textMuted.withValues(alpha: 0.7)),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: AppText.heading.copyWith(fontSize: 16)),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!, textAlign: TextAlign.center, maxLines: 6, overflow: TextOverflow.ellipsis, style: AppText.sub.copyWith(height: 1.45)),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ]),
        ),
      );
}

/// Failed load with a retry.
class LoadFailed extends StatelessWidget {
  final String what;
  final String? message;
  final VoidCallback onRetry;
  const LoadFailed({super.key, required this.what, this.message, required this.onRetry});

  bool get _denied => RegExp(r'access denied|have access|for admins only|not allowed|permission', caseSensitive: false).hasMatch(message ?? '');

  @override
  Widget build(BuildContext context) => _denied
      ? EmptyState(icon: Icons.lock_outline, title: 'You don\'t have access', message: 'Ask your admin for permission to open $what.')
      : EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Couldn\'t load $what',
        message: message,
        action: OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
      );
}

/// Amount and status at the end of a row. Never takes more than half the row:
/// a long amount in large text shrinks instead of pushing the title out.
class RightSide extends StatelessWidget {
  final List<Widget> children;
  const RightSide({super.key, required this.children});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.46),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final c in children) c is Text || c is HText ? FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: c) : c,
        ]),
      );
}

/// Label on the left, value on the right.
class FactRow extends StatelessWidget {
  final String label, value;
  final bool strong;
  final Color? valueColor;
  const FactRow(this.label, this.value, {super.key, this.strong = false, this.valueColor});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 5, child: HText(label, style: strong ? AppText.title : AppText.sub)),
          const SizedBox(width: 16),
          Expanded(
            flex: 6,
            child: HText(value, textAlign: TextAlign.right,
                style: (strong ? AppText.amount : AppText.body.copyWith(fontWeight: FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()]))
                    .copyWith(color: valueColor)),
          ),
        ]),
      );
}

/// Numbers side by side, separated by hairlines.
class FigureStrip extends StatelessWidget {
  /// (label, value, colour or null, tap or null)
  final List<(String, String, Color?, VoidCallback?)> items;
  final int columns;
  const FigureStrip(this.items, {super.key, this.columns = 3});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var r = 0; r < items.length; r += columns) ...[
          if (r > 0) Divider(height: 1, color: AppColors.divider),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // a figure alone on the last line takes the whole line
              for (var c = 0; c < (items.length - r == 1 ? 1 : columns); c++) ...[
                if (c > 0) VerticalDivider(width: 1, color: AppColors.divider),
                Expanded(child: r + c < items.length ? _cell(items[r + c], c == 0) : const SizedBox()),
              ],
            ]),
          ),
        ],
      ]);

  Widget _cell((String, String, Color?, VoidCallback?) f, bool first) => InkWell(
        onTap: f.$4,
        child: Padding(
          padding: EdgeInsets.fromLTRB(first ? 16 : 12, 12, 8, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(
              fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(f.$2, maxLines: 1, style: AppText.amount.copyWith(fontSize: 18, fontWeight: FontWeight.w700, color: f.$3)),
            ),
            const SizedBox(height: 2),
            Text(f.$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.meta),
          ]),
        ),
      );
}

/// Round avatar for the logged-in user: their profile photo when they have
/// one, otherwise the first letter of their name.
class UserAvatar extends StatelessWidget {
  final double radius;
  const UserAvatar({super.key, this.radius = 21});

  @override
  Widget build(BuildContext context) {
    final api = ApiService.instance;
    final name = api.userName;
    final initial = Text(
      name.isNotEmpty ? name[0].toUpperCase() : 'U',
      style: TextStyle(color: AppColors.header, fontWeight: FontWeight.w700, fontSize: radius * 0.85),
    );
    final url = api.profilePhotoUrl;
    final px = (radius * 2 * MediaQuery.devicePixelRatioOf(context)).round();
    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.white,
      child: url == null
          ? initial
          : ClipOval(
              child: Image.network(
                url,
                headers: api.imageHeaders,
                width: radius * 2,
                height: radius * 2,
                cacheWidth: px, // decode at the size shown, not the full photo
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => initial,
              ),
            ),
    );
  }
}

/// "Offline copy • saved 2 h ago" line under a header.
class SavedCopyNote extends StatelessWidget {
  final DateTime savedAt;
  const SavedCopyNote({super.key, required this.savedAt});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(children: [
          Icon(Icons.offline_pin_outlined, size: 15, color: AppColors.textMuted),
          const SizedBox(width: 6),
          Expanded(child: Text('Offline copy, saved ${savedAgo(savedAt)}', style: AppText.meta)),
        ]),
      );
}
