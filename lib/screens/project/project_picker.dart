import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import '../../widgets/edox.dart';

/// Bottom sheet to choose the working project. Returns true if one was entered.
Future<bool> showProjectPicker(BuildContext context) async {
  final res = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _ProjectPicker(),
  );
  return res ?? false;
}

/// A project chosen to filter by; [project] is null for every project.
class ProjectPick {
  final Map<String, dynamic>? project;
  const ProjectPick(this.project);
}

/// Chooses which project's figures to show, from all the projects this user
/// may open. The working project stays as it is. Null when nothing was chosen.
/// [withAll]: whether all projects together can be asked for.
/// [load]: a screen's own list of projects, in place of the user's.
Future<ProjectPick?> pickProjectFilter(BuildContext context, {String? selected, bool withAll = true, Future<List<Map<String, dynamic>>> Function()? load}) =>
    showModalBottomSheet<ProjectPick>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ProjectPicker(filter: true, withAll: withAll, selected: selected, load: load),
    );

/// What a filter shows for the chosen project.
String projectPickLabel(Map<String, dynamic>? p) =>
    p == null ? 'All projects' : [p['projectCode'], p['projectName']].where((v) => v != null && '$v'.isNotEmpty).join(', ');

class _ProjectPicker extends StatefulWidget {
  final bool filter, withAll;
  final String? selected;
  final Future<List<Map<String, dynamic>>> Function()? load;
  const _ProjectPicker({this.filter = false, this.withAll = false, this.selected, this.load});
  @override
  State<_ProjectPicker> createState() => _ProjectPickerState();
}

class _ProjectPickerState extends State<_ProjectPicker> {
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;
  String _q = '';
  String? _entering;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final p = await (widget.load ?? ApiService.instance.projects)();
      if (mounted) setState(() { _all = p; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _pick(Map<String, dynamic> p) async {
    if (widget.filter) return Navigator.pop(context, ProjectPick(p));
    setState(() => _entering = p['projectCode']?.toString());
    try {
      await ApiService.instance.enterProject(p);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _entering = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  String _sub(Map<String, dynamic> p, String code) =>
      [if (SearchScope.split(_q).any(code.toLowerCase().contains)) code, if (p['clientName'] != null) '${p['clientName']}'].join(', ');

  Widget _allRow(BuildContext context) => InkWell(
        onTap: () => Navigator.pop(context, const ProjectPick(null)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 17, 16, 17),
          child: Row(children: [
            Expanded(child: Text('All projects', style: AppText.title.copyWith(color: widget.selected == null ? AppColors.accent : null))),
            if (widget.selected == null) Icon(Icons.check_circle, color: AppColors.accent, size: 22),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final current = widget.filter ? widget.selected : ApiService.instance.projectCode;
    final all = widget.withAll && _q.isEmpty; // the first row is then "All projects"
    final list = _all.where((p) {
      if (_q.isEmpty) return true;
      return SearchScope.hits('${p['projectCode']} ${p['projectName']} ${p['clientName']}', _q);
    }).toList();

    return SearchScope(words: _q.isEmpty ? const [] : [_q], child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.94,
        minChildSize: 0.4,
        builder: (_, scroll) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SheetHandle(),
          Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 10), child: Text(widget.filter ? 'Show figures for' : 'Select project', style: AppText.heading)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SearchField(hint: 'Search project code or name', onChanged: (v) => setState(() => _q = v.trim().toLowerCase())),
          ),
          Divider(height: 1, color: AppColors.divider),
          Expanded(
            child: _loading
                ? const SkeletonRows(rows: 8, rowHeight: 68)
                : _error != null
                    ? LoadFailed(what: 'projects', message: _error, onRetry: _load)
                    : list.isEmpty && !all
                        ? EmptyState(icon: Icons.business_center_outlined, title: _q.isEmpty ? 'No projects assigned to you' : 'No matching project')
                        : ListView.separated(
                            controller: scroll,
                            itemCount: list.length + (all ? 1 : 0),
                            separatorBuilder: (_, __) => const RowLine(indent: 86),
                            itemBuilder: (_, i) {
                              if (all && i == 0) return _allRow(context);
                              final p = list[all ? i - 1 : i];
                              final code = p['projectCode']?.toString() ?? '';
                              final selected = code == current;
                              return InkWell(
                                onTap: _entering == null ? () => _pick(p) : null,
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
                                  child: Row(children: [
                                    ProjectTile(code: code, index: _all.indexOf(p)),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        HText('${p['projectName'] ?? code}', maxLines: 3,
                                            style: AppText.title.copyWith(height: 1.25, color: selected ? AppColors.accent : null)),
                                        // the code is on the plate; while searching it is repeated here to be marked
                                        if (_sub(p, code) case final sub when sub.isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          HText(sub, maxLines: 2, style: AppText.meta),
                                        ],
                                      ]),
                                    ),
                                    const SizedBox(width: 12),
                                    if (_entering == code)
                                      const SizedBox(width: 30, height: 26, child: EdoxLoader(size: 30))
                                    else if (selected)
                                      Icon(Icons.check_circle, color: AppColors.accent, size: 22),
                                  ]),
                                ),
                              );
                            },
                          ),
          ),
        ]),
      ),
    ));
  }
}
