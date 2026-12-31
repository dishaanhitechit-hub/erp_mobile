import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/access_control.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/pins.dart';
import '../../services/quick_access.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pp_widgets.dart';
import '../../services/comm_notifier.dart';
import '../../widgets/site_art.dart';
import '../common/record_pins.dart';
import '../common/notification_links.dart';
import '../modules/section_screen.dart';
import '../project/project_picker.dart';

/// Home: the project you are in, quick access, then
/// every section of the ERP you can open.
class HomeScreen extends StatelessWidget {
  final VoidCallback onSearch;
  const HomeScreen({super.key, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    final api = ApiService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([api, IssueAccess.changed, ApprovalAccess.changed]),
      builder: (context, _) {
        // My Approvals always stands in Quick access: no section for one icon
        final sections = [for (final s in visibleSections) if (s.key != 'approvals') s];
        final top = MediaQuery.paddingOf(context).top;
        return CustomScrollView(slivers: [
              SliverPersistentHeader(pinned: true, delegate: _HeaderDelegate(top: top, project: api.currentProject, onSearch: onSearch)),
              const SliverToBoxAdapter(child: _Quick()),
              const SliverToBoxAdapter(child: _PinnedRecords()),
              if (sections.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.lock_outline,
                    title: 'No modules available',
                    message: api.currentProject == null
                        ? 'Select a project to see the modules you can open.'
                        : 'You don\'t have access to any module in this project. Ask your admin, or switch project.',
                  ),
                ),
              SliverList.builder(
                itemCount: sections.length,
                itemBuilder: (context, i) {
                  final s = sections[i], mods = [...s.visibleModules, ...s.comingSoon];
                  return SectionCard(
                    title: s.title,
                    actionLabel: mods.length > 8 ? 'View all ${mods.length}' : null,
                    onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SectionScreen(section: s))),
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: ModuleGrid(modules: mods.take(8).toList()),
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ]);
      },
    );
  }
}

/// Eight modules one tap away, chosen by [quickAccess].
class _Quick extends StatelessWidget {
  const _Quick();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        // also when the rights change with the project
        listenable: Listenable.merge([ApiService.instance, ApprovalAccess.changed, ModuleUse.instance, Pins.modules]),
        builder: (context, _) {
          final mods = quickAccess();
          if (mods.isEmpty) return const SizedBox.shrink();
          return SectionCard(
            title: 'Quick access',
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ModuleGrid(modules: mods),
              if (Pins.modules.value.isEmpty)
                Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 4), child: Text('Press and hold any module to keep it here.', style: AppText.meta)),
            ]),
          );
        },
      );
}

/// Bills, orders and other records the user pinned.
class _PinnedRecords extends StatelessWidget {
  const _PinnedRecords();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([ApiService.instance, RecordPins.instance]),
        builder: (context, _) {
          final records = visiblePins();
          if (records.isEmpty) return const SizedBox.shrink();
          return SectionCard(
            title: 'Pinned records',
            actionLabel: records.length > 4 ? 'View all ${records.length}' : null,
            onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PinnedRecordsScreen())),
            padding: EdgeInsets.zero,
            child: Column(children: [for (final p in records.take(4)) PinnedRecordRow(p, key: ValueKey(p.key))]),
          );
        },
      );
}

/// Project, alerts and search over the site drawing. Scrolling folds the
/// drawing away; project and search stay.
class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  final double top;
  final Map<String, dynamic>? project;
  final VoidCallback onSearch;
  _HeaderDelegate({required this.top, required this.project, required this.onSearch});

  static const _row = 58.0, _hello = 64.0, _bridge = 92.0, _art = _hello + _bridge, _search = 60.0;

  @override
  double get minExtent => top + _row + _search;
  @override
  double get maxExtent => top + _row + _art + _search;
  @override
  bool shouldRebuild(_HeaderDelegate old) => true; // colours and project may have changed

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final open = (1 - shrinkOffset / _art).clamp(0.0, 1.0);
    return ColoredBox(
      color: AppColors.header,
      child: ClipRect(
        child: Stack(children: [
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: BlueprintPainter(const Color(0x14FFFFFF), AppColors.palette.motif)))),
          // slides up behind the project row; no fading, so nothing to blend
          Positioned(
            left: 0, right: 0, top: top + _row - (1 - open) * _art, height: _art,
            child: const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: _hello, child: _Hello()),
              Expanded(child: SiteArt()),
            ]),
          ),
          Positioned(left: 0, right: 0, top: 0, height: top + _row, child: _ProjectRow(top: top, project: project, solid: open < 1)),
          Positioned(
            left: 16, right: 16, bottom: 10, height: 46,
            child: Hero(
              tag: 'erp-search',
              child: Material(
                color: AppColors.bgCard,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: onSearch,
                  child: Row(children: [
                    const SizedBox(width: 12),
                    Icon(Icons.search, size: 21, color: AppColors.textMuted),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Search the whole ERP', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.textMuted, fontSize: 14.5))),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// "Hi, Rahul" and today's date.
class _Hello extends StatelessWidget {
  const _Hello();
  static final _date = DateFormat('EEEE, d MMMM');

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final born = DateTime.tryParse('${ApiService.instance.currentUser?['dateOfBirth'] ?? ''}');
    final birthday = born != null && born.month == now.month && born.day == now.day;
    final name = firstName(ApiService.instance.userName);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15, // the space above the drawing is fixed
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(birthday ? 'Happy birthday, $name' : 'Hi, $name', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 24, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_date.format(now), maxLines: 1, style: const TextStyle(color: Color(0xDEFFFFFF), fontSize: 14, height: 1.3)),
          ),
        ]),
      ),
    );
  }
}

/// What to call someone: "Rahul Sharma" → "Rahul", "Md. Asif Khan" → "Asif",
/// "S K Roy" stays whole.
String firstName(String full) {
  final words = [for (final w in full.trim().split(RegExp(r'[\s_]+'))) if (w.isNotEmpty) w];
  if (words.isEmpty) return full;
  const titles = {'mr', 'mrs', 'ms', 'miss', 'dr', 'er', 'md', 'mohd', 'shri', 'smt', 'sri', 'prof'};
  while (words.length > 1 && titles.contains(words.first.toLowerCase().replaceAll('.', ''))) { words.removeAt(0); }
  final w = words.first.replaceAll('.', '').length < 3 ? words.join(' ') : words.first;
  return w == w.toLowerCase() ? w[0].toUpperCase() + w.substring(1) : w;
}

class _ProjectRow extends StatelessWidget {
  final double top;
  final Map<String, dynamic>? project;
  final bool solid; // the drawing is passing underneath
  const _ProjectRow({required this.top, required this.project, required this.solid});

  @override
  Widget build(BuildContext context) {
    final p = project;
    return ColoredBox(
      color: solid ? AppColors.header : Colors.transparent,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, top, 4, 0),
        child: Row(children: [
          Expanded(
            child: Semantics(
              button: true,
              label: 'Switch project',
              child: InkWell(
                onTap: () => showProjectPicker(context),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                      child: Text(p == null ? 'Select project' : '${p['projectName'] ?? p['projectCode']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 18, height: 1.25, fontWeight: FontWeight.w600)),
                    ),
                    const Icon(Icons.arrow_drop_down, color: Colors.white, size: 24),
                  ]),
                  Text(p == null ? 'Choose where you are working' : [p['projectCode'], if (p['clientName'] != null) p['clientName']].join(', '),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xC4FFFFFF), fontSize: 12.5, height: 1.3)),
                ]),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: CommNotifier.instance,
            builder: (_, __) {
              final n = CommNotifier.instance.unreadAlerts;
              return IconButton(
                tooltip: n == 0 ? 'Alerts' : '$n unread alerts',
                onPressed: () => CommNotifier.instance.showTab(CommTab.alerts),
                icon: Badge(isLabelVisible: n > 0, label: Text(n > 99 ? '99+' : '$n'), child: const Icon(Icons.notifications_none, color: Colors.white, size: 25)),
              );
            },
          ),
        ]),
      ),
    );
  }
}
