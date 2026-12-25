import 'package:flutter/material.dart';
import '../../config/module_registry.dart';
import '../../widgets/pp_widgets.dart';
import 'filtered_report_screen.dart';
import 'list_screen.dart';

/// A module made of several lists or reports side by side. Each tab loads the
/// first time it is opened and keeps its place after that.
class TabsScreen extends StatelessWidget {
  final ErpModule module;
  const TabsScreen({super.key, required this.module});

  @override
  Widget build(BuildContext context) {
    final views = module.visibleViews;
    return DefaultTabController(
      length: views.length,
      child: Scaffold(
        appBar: PPAppBar(title: module.title, subtitle: projectLine(module), actions: [PinAction(module)]),
        body: Column(children: [
          if (views.length > 1) PPTabs([for (final v in views) v.title]),
          Expanded(child: TabBarView(children: [for (final v in views) moduleBody(v)])),
        ]),
      ),
    );
  }
}

/// The content of a list or report module without its own header.
Widget moduleBody(ErpModule m) => switch (m.kind) {
      ModuleKind.report || ModuleKind.filtered => ReportBody(module: m),
      _ => ModuleListBody(module: m),
    };
