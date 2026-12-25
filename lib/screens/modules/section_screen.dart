import 'package:flutter/material.dart';
import '../../config/module_registry.dart';
import '../../widgets/pp_widgets.dart';

/// All modules of one section, split by sub-group.
class SectionScreen extends StatelessWidget {
  final ModuleSection section;
  const SectionScreen({super.key, required this.section});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: section.title),
        body: SectionBody(section: section),
      );
}

class SectionBody extends StatelessWidget {
  final ModuleSection section;
  final int columns;
  const SectionBody({super.key, required this.section, this.columns = 4});

  @override
  Widget build(BuildContext context) {
    final groups = [
      for (final g in section.groups)
        if ([for (final m in g.modules) if (m.canView) m] case final mods when mods.isNotEmpty) ModuleGroup(g.title, mods),
    ];
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: groups.length,
      itemBuilder: (_, i) => SectionCard(
        title: groups[i].title,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: ModuleGrid(modules: groups[i].modules, columns: columns),
      ),
    );
  }
}
