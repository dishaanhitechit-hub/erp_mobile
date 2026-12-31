import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/action_kit.dart';
import '../../widgets/entry_form.dart';
import '../../widgets/pp_widgets.dart';

/// The day's report in the site's own words: the same fields as on the web.
class DprEditScreen extends StatefulWidget {
  final Map<String, dynamic> report;
  const DprEditScreen({super.key, required this.report});
  @override
  State<DprEditScreen> createState() => _DprEditScreenState();
}

class _Work {
  final TextEditingController area, text;
  final Map<String, dynamic> rest; // photo_ids stay with the line
  _Work(Map m)
      : area = TextEditingController(text: '${m['area'] ?? ''}'),
        text = TextEditingController(text: '${m['description'] ?? ''}'),
        rest = Map<String, dynamic>.from(m);
  void dispose() { area.dispose(); text.dispose(); }
}

class _DprEditScreenState extends State<DprEditScreen> {
  late final Map<String, dynamic> _content = widget.report['content'] is Map ? Map<String, dynamic>.from(widget.report['content'] as Map) : {};
  late final Map<String, dynamic> _manpower = _content['manpower'] is Map ? Map<String, dynamic>.from(_content['manpower'] as Map) : {};
  late final _summary = TextEditingController(text: '${widget.report['summary'] ?? ''}');
  late final _remarks = TextEditingController(text: '${widget.report['remarks'] ?? ''}');
  late final _weather = TextEditingController(text: '${widget.report['weather'] ?? ''}');
  late final _people = TextEditingController(text: '${_manpower['total'] ?? widget.report['manpowerTotal'] ?? ''}');
  late final List<_Work> _work = [for (final w in (_content['work_done'] as List? ?? []).whereType<Map>()) _Work(w)];
  late final List<TextEditingController> _issues = [for (final i in (_content['issues'] as List? ?? [])) TextEditingController(text: '$i')];
  final _gone = <VoidCallback>[]; // removed lines are let go with the page
  late final String _before = _now();
  bool _saving = false, _done = false;
  String? _summaryError;

  @override
  void initState() {
    super.initState();
    _before; // what was there when the page opened
  }

  @override
  void dispose() {
    for (final c in [_summary, _remarks, _weather, _people, ..._issues]) { c.dispose(); }
    for (final w in _work) { w.dispose(); }
    for (final f in _gone) { f(); }
    super.dispose();
  }

  String _now() => [
        _summary.text, _remarks.text, _weather.text, _people.text,
        for (final w in _work) '${w.area.text}|${w.text.text}',
        for (final i in _issues) i.text,
      ].join('\n');

  void _typed([String? _]) => setState(() {});

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_summary.text.trim().isEmpty) return setState(() => _summaryError = 'Write a short summary of the day');
    setState(() { _saving = true; _summaryError = null; });
    final nav = Navigator.of(context);
    final ok = await runAction(
      context,
      () => ApiService.instance.put('/project-mgmt/dpr/edit/${widget.report['id']}', body: {
        'summary': _summary.text.trim(),
        'remarks': _remarks.text.trim(),
        'weather': _weather.text.trim(),
        'content': {
          'work_done': [
            for (final w in _work)
              if (w.area.text.trim().isNotEmpty || w.text.text.trim().isNotEmpty) {...w.rest, 'area': w.area.text.trim(), 'description': w.text.text.trim()},
          ],
          'issues': [for (final i in _issues) if (i.text.trim().isNotEmpty) i.text.trim()],
          'manpower': {..._manpower, 'total': (double.tryParse(_people.text.trim()) ?? 0).toInt()},
        },
      }),
      'Report saved',
    );
    if (!mounted) return;
    setState(() { _saving = false; _done = ok; });
    if (ok) nav.pop(true);
  }

  Widget _removeButton(String what, VoidCallback onTap) => IconButton(tooltip: 'Remove $what', onPressed: () => setState(onTap), icon: Icon(Icons.delete_outline, color: AppColors.textMuted, size: 21));

  @override
  Widget build(BuildContext context) => EntryPage(
        title: 'Edit report',
        subtitle: '${widget.report['dprNo'] ?? ''}',
        dirty: !_done && _now() != _before,
        busy: _saving,
        bottom: SizedBox(width: double.infinity, child: FilledButton(onPressed: _saving ? null : _save, child: const Text('Save report'))),
        children: [
          SectionCard(
            title: 'The day',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              EntryText('Summary', _summary, required: true, lines: 3, error: _summaryError, onChanged: _typed),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: EntryText('Workers on site', _people, number: true, onChanged: _typed)),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: EntryText('Weather', _weather, onChanged: _typed)),
              ]),
            ]),
          ),
          SectionCard(
            title: 'Work done',
            actionLabel: 'Add work',
            onAction: () => setState(() => _work.add(_Work(const {'photo_ids': <int>[]}))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_work.isEmpty) Text('Nothing written yet.', style: AppText.sub),
              for (final (i, w) in _work.indexed)
                Row(key: ObjectKey(w), crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(children: [
                      EntryText('Area ${i + 1}', w.area, hint: 'e.g. Block C, 2nd floor', onChanged: _typed),
                      EntryText('What was done', w.text, lines: 2, onChanged: _typed),
                    ]),
                  ),
                  Padding(padding: const EdgeInsets.only(top: 24), child: _removeButton('area ${i + 1}', () { _gone.add(w.dispose); _work.remove(w); })),
                ]),
            ]),
          ),
          SectionCard(
            title: 'Issues',
            actionLabel: 'Add issue',
            onAction: () => setState(() => _issues.add(TextEditingController())),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_issues.isEmpty) Text('None.', style: AppText.sub),
              for (final (i, c) in _issues.indexed)
                Row(key: ObjectKey(c), crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: EntryText('Issue ${i + 1}', c, lines: 2, onChanged: _typed)),
                  Padding(padding: const EdgeInsets.only(top: 24), child: _removeButton('issue ${i + 1}', () { _gone.add(c.dispose); _issues.remove(c); })),
                ]),
            ]),
          ),
          SectionCard(title: 'Engineer\'s remarks', child: EntryText('Remarks', _remarks, lines: 3, onChanged: _typed)),
        ],
      );
}
