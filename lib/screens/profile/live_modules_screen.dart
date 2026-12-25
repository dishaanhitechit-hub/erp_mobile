import 'package:flutter/material.dart';
import '../../config/module_registry.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_styles.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/pp_widgets.dart';
import '../common/module_router.dart';

/// How much of the ERP is on the phone, counted from the module list itself.
class LiveModules {
  LiveModules._();
  static final all = [for (final s in allSections) ...s.modules];
  static int get live => all.where((m) => m.available).length;
  static List<ErpModule> get soon => [for (final m in all) if (!m.available) m];
  static int get mine => all.where((m) => m.available && m.canView).length;
}

/// One line, one colour per section, as wide as its share of the modules.
/// What is still coming is the pale end.
class LiveBar extends StatelessWidget {
  const LiveBar({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${LiveModules.live} of ${LiveModules.all.length} modules are live',
        child: SizedBox(
          height: 8,
          child: Row(children: [
            for (final s in allSections)
              if (s.modules.where((m) => m.available).length case final n when n > 0)
                Expanded(flex: n, child: Container(margin: const EdgeInsets.only(right: 2), color: sectionColor(s.key))),
            if (LiveModules.soon.isNotEmpty) Expanded(flex: LiveModules.soon.length, child: ColoredBox(color: AppColors.divider)),
          ]),
        ),
      );
}

/// Every section: what is live, what this user can open, and what is coming.
class LiveModulesScreen extends StatelessWidget {
  const LiveModulesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: 'Modules on mobile', subtitle: '${LiveModules.live} live, ${LiveModules.soon.length} coming soon'),
        body: ListView(children: [
          for (final s in allSections) _Section(s),
          SizedBox(height: 16 + MediaQuery.paddingOf(context).bottom),
        ]),
      );
}

class _Section extends StatelessWidget {
  final ModuleSection s;
  const _Section(this.s);

  @override
  Widget build(BuildContext context) {
    final live = s.modules.where((m) => m.available).length, mine = s.visibleModules.length;
    final soon = [for (final m in s.modules) if (!m.available) m];
    return Material(
      color: AppColors.bgCard,
      child: Container(
        margin: const EdgeInsets.only(left: 16),
        padding: const EdgeInsets.fromLTRB(0, 14, 16, 14),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(styled(s.icon), size: 24, color: sectionColor(s.key)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.title, style: AppText.title),
              const SizedBox(height: 2),
              Text(mine == live ? 'You can open all of them' : mine == 0 ? (s.key == 'approvals' ? 'Shows once you approve for a module' : 'Not in your access for this project') : 'You can open $mine', style: AppText.sub),
              for (final m in soon)
                InkWell(
                  onTap: () => showComingSoon(context, m),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(children: [
                      Expanded(child: Text(m.title, style: AppText.body)),
                      StatusBadge('Coming soon', color: AppColors.warning),
                    ]),
                  ),
                ),
            ]),
          ),
          const SizedBox(width: 12),
          Text('$live live', style: AppText.amount.copyWith(fontSize: 14, color: AppColors.success)),
        ]),
      ),
    );
  }
}
