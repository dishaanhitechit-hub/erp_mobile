import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/pins.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_styles.dart';
import '../../widgets/pp_widgets.dart';
import 'detail_screen.dart';

/// The pin for a record, or null when it cannot be found again (a list that
/// is not in the menu, or a row without an id).
RecordPin? pinFor(ErpModule m, Map<String, dynamic> r, RowInfo info) {
  final id = r[m.idKey];
  if (id == null || moduleByKey(m.key) == null) return null;
  return RecordPin(module: m.key, id: '$id', title: info.title, sub: info.subtitle, project: m.projectScoped ? ApiService.instance.projectCode : null);
}

Future<void> toggleRecordPin(BuildContext context, RecordPin p) async {
  final messenger = ScaffoldMessenger.of(context), pins = RecordPins.instance;
  HapticFeedback.selectionClick();
  final was = pins.has(p.module, p.id), ok = await pins.toggle(p);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 3),
      content: Text(!ok ? 'You can pin up to ${RecordPins.most} records. Unpin one first.' : was ? '${p.title} unpinned' : '${p.title} pinned'),
      action: ok ? SnackBarAction(label: 'Undo', onPressed: () => pins.toggle(p)) : null,
    ));
}

/// Press and hold on a record in a list.
Future<void> showRecordMenu(BuildContext context, RecordPin p, VoidCallback open) async {
  HapticFeedback.mediumImpact();
  final on = RecordPins.instance.has(p.module, p.id);
  final pick = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.title, style: AppText.heading),
            if (p.sub != null) Text(p.sub!, style: AppText.sub),
          ]),
        ),
        ListTile(leading: Icon(on ? Icons.push_pin : Icons.push_pin_outlined, color: AppColors.accent), title: Text(on ? 'Unpin' : 'Pin to top'), onTap: () => Navigator.pop(c, 'pin')),
        ListTile(leading: Icon(Icons.copy_outlined, color: AppColors.accent), title: const Text('Copy number'), onTap: () => Navigator.pop(c, 'copy')),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (!context.mounted) return;
  if (pick == 'pin') await toggleRecordPin(context, p);
  if (pick == 'copy') await Clipboard.setData(ClipboardData(text: p.title));
}

/// Opens a pinned record; it loads by its id, or from the offline copy.
void openRecordPin(BuildContext context, RecordPin p) {
  final m = moduleByKey(p.module);
  if (m == null || !m.canView) return;
  Navigator.push(context, MaterialPageRoute(
      builder: (_) => DetailScreen(module: m, record: {m.idKey: int.tryParse(p.id) ?? p.id, if (m.titleKey != null) m.titleKey!: p.title, if (m.subtitleKey != null && p.sub != null) m.subtitleKey!: p.sub})));
}

/// Pinned records this user may open in the current project.
List<RecordPin> visiblePins() => [
      for (final p in RecordPins.instance.value)
        if ((p.project == null || p.project == ApiService.instance.projectCode) && (moduleByKey(p.module)?.canView ?? false)) p,
    ];

class PinnedRecordRow extends StatelessWidget {
  final RecordPin pin;

  /// Which module it is from; not needed inside that module's own list.
  final bool showModule;
  const PinnedRecordRow(this.pin, {super.key, this.showModule = true});

  @override
  Widget build(BuildContext context) {
    final m = moduleByKey(pin.module)!;
    return Material(
      color: AppColors.bgCard,
      child: InkWell(
        onTap: () => openRecordPin(context, pin),
        onLongPress: () => showRecordMenu(context, pin, () => openRecordPin(context, pin)),
        child: Container(
          margin: const EdgeInsets.only(left: 16),
          padding: const EdgeInsets.fromLTRB(0, 11, 16, 11),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
          child: Row(children: [
            if (showModule) ...[Icon(styled(m.icon), size: 22, color: sectionColor(m.section)), const SizedBox(width: 14)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(pin.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.title),
                if (pin.sub != null || showModule)
                  Padding(padding: const EdgeInsets.only(top: 2), child: Text([if (showModule) moduleTitle(m), if (pin.sub != null) pin.sub!].join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.sub)),
              ]),
            ),
            const SizedBox(width: 12),
            Icon(Icons.push_pin, size: 15, color: AppColors.textMuted),
          ]),
        ),
      ),
    );
  }
}

/// All pinned records.
class PinnedRecordsScreen extends StatelessWidget {
  const PinnedRecordsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PPAppBar(title: 'Pinned records'),
        body: ValueListenableBuilder(
          valueListenable: RecordPins.instance,
          builder: (_, __, ___) {
            final l = visiblePins();
            return l.isEmpty
                ? const EmptyState(icon: Icons.push_pin_outlined, title: 'Nothing pinned', message: 'Press and hold a record in any list to pin it.')
                : ListView.builder(itemCount: l.length, itemBuilder: (_, i) => PinnedRecordRow(l[i], key: ValueKey(l[i].key)));
          },
        ),
      );
}
