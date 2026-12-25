import 'package:flutter/material.dart';
import '../../config/access_control.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_styles.dart';
import '../../widgets/pp_widgets.dart';
import '../search/search_screen.dart';
import 'section_screen.dart';

/// "Modules" tab: every section in a rail on the left, its modules beside it.
class ModulesScreen extends StatefulWidget {
  const ModulesScreen({super.key});
  @override
  State<ModulesScreen> createState() => _ModulesScreenState();
}

class _ModulesScreenState extends State<ModulesScreen> {
  String? _key;

  @override
  Widget build(BuildContext context) =>
      // Rebuild when the project (and so the permissions) changes.
      ListenableBuilder(listenable: Listenable.merge([ApiService.instance, IssueAccess.changed, ApprovalAccess.changed]), builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final sections = visibleSections;
    final bar = PPAppBar(title: 'All Modules', actions: [
      IconButton(tooltip: 'Search', icon: const Icon(Icons.search, color: Colors.white), onPressed: () => Navigator.push(context, SearchScreen.route())),
    ]);
    if (sections.isEmpty) {
      return Column(children: [
        bar,
        const Expanded(
          child: EmptyState(icon: Icons.lock_outline, title: 'No modules available', message: 'You don\'t have access to any module in this project.'),
        ),
      ]);
    }
    final now = sections.firstWhere((s) => s.key == _key, orElse: () => sections.first);
    return Column(children: [
      bar,
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 88,
            child: ListView(padding: EdgeInsets.zero, children: [
              for (final s in sections) _RailItem(section: s, selected: s.key == now.key, onTap: () => setState(() => _key = s.key)),
            ]),
          ),
          Expanded(
            child: ColoredBox(
              color: AppColors.bgCard,
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
                reverseDuration: Duration.zero, // the old page goes at once: never two grids to paint
                transitionBuilder: (child, a) => SlideTransition(position: Tween(begin: const Offset(0, 0.02), end: Offset.zero).animate(a), child: child),
                child: SectionBody(key: ValueKey(now.key), section: now, columns: 3),
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _RailItem extends StatelessWidget {
  final ModuleSection section;
  final bool selected;
  final VoidCallback onTap;
  const _RailItem({required this.section, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = sectionColor(section.key);
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? AppColors.bgCard : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            Container(
              constraints: const BoxConstraints(minHeight: 74),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(styled(section.icon), size: 24, color: selected ? c : AppColors.textMuted),
                const SizedBox(height: 5),
                Text(section.shortTitle, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, height: 1.2, color: selected ? AppColors.textPrimary : AppColors.textSecondary, fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
              ]),
            ),
            Positioned(
              left: 0, top: 0, bottom: 0,
              child: Center(child: AnimatedContainer(duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic, width: 3, height: selected ? 44 : 0, color: c)),
            ),
          ]),
        ),
      ),
    );
  }
}
