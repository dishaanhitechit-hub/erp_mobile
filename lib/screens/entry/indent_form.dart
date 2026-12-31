import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../services/chat_files.dart';
import '../../services/record_changes.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/action_kit.dart';
import '../../widgets/entry_form.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/pp_widgets.dart';

/// Same four as the web (config/categoryOptions.config.js).
const indentCategories = {'MAT_001': 'Material', 'SER_001': 'Service', 'EXP_001': 'Expenses', 'COM_001': 'Composite'};

/// One item asked for.
class IndentLine {
  final String code, name, unit;
  final bool isAsset;
  final double qty;
  final String location, note;
  const IndentLine({required this.code, required this.name, this.unit = '', this.isAsset = false, required this.qty, required this.location, this.note = ''});

  static IndentLine fromRecord(Map r) => IndentLine(
        code: '${r['itemCode'] ?? ''}',
        name: '${r['itemName'] ?? r['itemCode'] ?? ''}',
        unit: '${r['unit'] ?? ''}',
        isAsset: r['isAsset'] == true,
        qty: (r['qty'] as num?)?.toDouble() ?? 0,
        location: '${r['location'] ?? ''}',
        note: '${r['note'] ?? ''}',
      );

  Map<String, dynamic> toJson() => {'itemCode': code, 'isAsset': isAsset, 'qty': qty, 'location': location, 'note': note};
}

/// New indent, or one that is still a draft or was sent back.
class IndentForm extends StatefulWidget {
  final int? id;
  const IndentForm({super.key, this.id});
  @override
  State<IndentForm> createState() => _IndentFormState();
}

class _IndentFormState extends State<IndentForm> {
  final _api = ApiService.instance;
  static const _types = {'pdf', 'xls', 'xlsx', 'jpg', 'jpeg', 'png', 'webp', 'gif'};

  late int? _id = widget.id; // set after the first save, so a second try does not add another indent
  String? _no, _category, _priority, _savedFile, _loadError;
  DateTime? _date = DateTime.now(), _within;
  late final _placedBy = TextEditingController(text: widget.id == null ? _api.userName : '');
  final _register = TextEditingController(), _order = TextEditingController(), _remarks = TextEditingController();
  List<IndentLine> _lines = [];
  ChatFile? _file;

  List<Map<String, dynamic>> _items = [];
  List<String> _places = [];
  bool _itemsBusy = false, _loading = false, _saving = false, _dirty = false, _saved = false;
  String? _itemsError, _placesError;
  Map<String, String> _errors = {};
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    for (final c in [_placedBy, _register, _order, _remarks]) { c.addListener(_typed); }
    _loadPlaces();
    if (widget.id != null) _load();
  }

  @override
  void dispose() {
    for (final c in [_placedBy, _register, _order, _remarks]) { c.dispose(); }
    _scroll.dispose();
    super.dispose();
  }

  bool _filling = false;
  void _typed() {
    // also called when only the cursor moves
    if (!_filling && !_dirty && _texts() != _textsBefore) setState(() => _dirty = true);
  }

  String _texts() => [_placedBy, _register, _order, _remarks].map((c) => c.text).join('\n');
  late String _textsBefore = _texts();

  void _set(VoidCallback f) => setState(() { f(); _dirty = true; });

  Future<void> _load() async {
    setState(() { _loading = true; _loadError = null; });
    try {
      final d = await _api.get('/resource/indent/${widget.id}', projectScoped: false);
      final r = d is List ? (d.isEmpty ? null : d.first) : d;
      if (r is! Map) throw ApiException('This indent was not found.', 404);
      if (!mounted) return;
      _filling = true;
      _placedBy.text = '${r['indentPlacedBy'] ?? ''}';
      _register.text = '${r['siteRegSerialNo'] ?? ''}';
      _order.text = '${r['saleOrderNo'] ?? ''}';
      _remarks.text = '${r['remarks'] ?? ''}';
      _filling = false;
      _textsBefore = _texts();
      setState(() {
        _no = '${r['indentNo'] ?? ''}';
        _category = r['categoryCode'] as String?;
        _priority = r['priority'] as String?;
        _date = DateTime.tryParse('${r['indentDate'] ?? ''}');
        _within = DateTime.tryParse('${r['requiredWithin'] ?? ''}');
        final f = '${r['indentFile'] ?? ''}';
        _savedFile = f.isEmpty ? null : f;
        _lines = [for (final i in (r['items'] as List? ?? []).whereType<Map>()) IndentLine.fromRecord(i)];
      });
      _loadItems();
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadPlaces() async {
    try {
      final d = await _api.get('/setting/project-location/${_api.projectCode}', projectScoped: false);
      if (!mounted) return;
      setState(() {
        _placesError = null;
        _places = {for (final l in RecordUtils.extractList(d)) if (l['locationType'] == 'Use' && '${l['locationName'] ?? ''}'.isNotEmpty) '${l['locationName']}'}.toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _placesError = e.message);
    }
  }

  Future<void> _loadItems() async {
    final of = _category;
    if (of == null) return;
    setState(() { _itemsBusy = true; _itemsError = null; _items = []; });
    try {
      final d = await _api.get('/resource/indent/items-by-category', params: {'categoryCode': of}, projectScoped: false);
      if (mounted && of == _category) setState(() => _items = RecordUtils.extractList(d));
    } on ApiException catch (e) {
      if (mounted && of == _category) setState(() => _itemsError = e.message);
    } finally {
      if (mounted && of == _category) setState(() => _itemsBusy = false);
    }
  }

  Future<void> _pickCategory(String c) async {
    if (c == _category) return;
    if (_lines.isNotEmpty) {
      final n = _lines.length;
      final ok = await confirmAction(context, title: 'Change the category?', message: 'The $n item${n == 1 ? '' : 's'} added belong to ${indentCategories[_category] ?? 'the old category'} and will be removed.', yes: 'Change');
      if (!ok || !mounted) return;
    }
    _set(() { _category = c; _lines = []; _errors.remove('category'); });
    _loadItems();
  }

  Future<void> _editLine([int? at]) async {
    if (_category == null) return setState(() => _errors = {..._errors, 'category': 'Choose the category first'});
    if (_placesError != null) _loadPlaces();
    if (_itemsError != null) await _loadItems();
    if (!mounted) return;
    var i = at;
    while (true) {
      final r = await showModalBottomSheet<(IndentLine, bool)>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _LineSheet(line: i == null ? null : _lines[i], items: _items, places: _places, place: _lines.lastOrNull?.location, problem: _itemsError ?? _placesError),
      );
      if (r == null || !mounted) return;
      _set(() {
        i == null ? _lines = [..._lines, r.$1] : _lines[i] = r.$1;
        _errors.remove('items');
      });
      if (!r.$2) return; // "Save and add next" goes on with an empty line
      i = null;
    }
  }

  void _removeLine(int i) {
    final gone = _lines[i];
    _set(() => _lines = [..._lines]..removeAt(i));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${gone.name} removed'),
        action: SnackBarAction(label: 'Undo', onPressed: () { if (mounted) _set(() => _lines = [..._lines]..insert(i.clamp(0, _lines.length), gone)); }),
      ));
  }

  Map<String, String> _check() => {
        if (_category == null) 'category': 'Choose a category',
        if (_priority == null) 'priority': 'Choose a priority',
        if (_date == null) 'date': 'Choose the indent date',
        if (_within == null) 'within': 'Choose by when it is needed',
        if (_within != null && _date != null && DateUtils.dateOnly(_within!).isBefore(DateUtils.dateOnly(_date!))) 'within': 'This is before the indent date',
        if (_placedBy.text.trim().isEmpty) 'placedBy': 'Write who placed the indent',
        if (_register.text.trim().isEmpty) 'register': 'Write the site register serial number',
        if (_order.text.trim().isEmpty) 'order': 'Write the sale order number',
        // the server refuses both of these
        if (_id != null && _remarks.text.trim().isEmpty) 'remarks': 'Write a remark: the ERP needs one when an indent is changed',
        if (_file == null && _savedFile == null) 'file': 'Attach the indent slip',
        if (_lines.isEmpty) 'items': 'Add at least one item',
      };

  Future<void> _save({required bool submit}) async {
    FocusScope.of(context).unfocus();
    final wrong = _check();
    setState(() => _errors = wrong);
    if (wrong.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(wrong.length == 1 ? wrong.values.first : '${wrong.length} things are still missing, marked in red')));
      // everything but the items stands above them
      if (wrong.keys.any((k) => k != 'items' && k != 'file' && k != 'remarks')) _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      return;
    }
    if (submit && !await confirmAction(context, title: 'Submit this indent?', message: 'It goes for approval and cannot be changed after that.', yes: 'Submit')) return;
    if (!mounted) return;
    setState(() => _saving = true);
    final m = ScaffoldMessenger.of(context), nav = Navigator.of(context);
    try {
      if (_dirty || _id == null) await _store();
      if (submit) {
        await _api.post('/resource/indent/submit/$_id');
        RecordChanges.tell('indent');
      }
      m.showSnackBar(SnackBar(content: Text(submit ? 'Indent ${_no ?? ''} submitted for approval' : 'Indent ${_no ?? ''} saved as draft')));
      _dirty = false;
      nav.pop();
    } on ApiException catch (e) {
      m
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 6),
          content: Text(e.code == 408 && _id == null
              ? 'No answer from the server. Look in the list before saving again: the indent may already be there.'
              : _saved && submit ? 'Saved as draft, but not submitted. ${e.message}' : e.message),
          backgroundColor: AppColors.danger,
        ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _store() async {
    final d = await _api.uploadFiles(
      _id == null ? '/resource/indent/create' : '/resource/indent/update/$_id',
      method: _id == null ? 'POST' : 'PUT',
      fields: {
        'projectCode': _api.projectCode ?? '',
        'categoryCode': _category!,
        'priority': _priority!,
        'indentDate': isoDay(_date!),
        'requiredWithin': isoDay(_within!),
        'indentPlacedBy': _placedBy.text.trim(),
        'siteRegSerialNo': _register.text.trim(),
        'saleOrderNo': _order.text.trim(),
        'remarks': _remarks.text.trim(),
        'items': jsonEncode([for (final l in _lines) l.toJson()]),
      },
      files: [if (_file != null) ('indentFile', _file!.path)],
      names: {if (_file != null) _file!.path: _file!.name},
    );
    if (d is Map) {
      _id = (d['indentId'] as num?)?.toInt() ?? _id;
      _no = '${d['indentNo'] ?? _no ?? ''}';
      if (d['indentFile'] is String) _savedFile = d['indentFile'] as String;
    }
    _savedFile ??= _file?.name;
    _file = null;
    _dirty = false;
    _saved = true;
    _textsBefore = _texts();
    RecordChanges.tell('indent');
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.id == null ? 'New Indent' : 'Edit Indent${_no == null ? '' : ' $_no'}';
    if (_loading || _loadError != null) {
      return Scaffold(
        appBar: PPAppBar(title: title),
        body: _loading ? const SkeletonRows(rows: 8) : LoadFailed(what: 'the indent', message: _loadError, onRetry: _load),
      );
    }
    return EntryPage(
      title: title,
      subtitle: '${_api.projectCode}, ${_api.currentProject?['projectName'] ?? ''}',
      dirty: _dirty,
      busy: _saving,
      scroll: _scroll,
      bottom: Row(children: [
        Expanded(child: OutlinedButton(onPressed: _saving ? null : () => _save(submit: false), child: const Text('Save draft'))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton(onPressed: _saving ? null : () => _save(submit: true), child: const Text('Submit'))),
      ]),
      children: [
        SectionCard(
          title: 'Indent',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            EntryPills('Category', required: true, options: indentCategories, value: _category, error: _errors['category'], onChanged: _pickCategory),
            EntryPills('Priority', required: true, options: const {'High': 'High', 'Medium': 'Medium'}, value: _priority, error: _errors['priority'], onChanged: (v) => _set(() { _priority = v; _errors.remove('priority'); })),
            EntryDate('Indent date', required: true, value: _date, error: _errors['date'], onChanged: (d) => _set(() { _date = d; _errors.remove('date'); })),
            EntryDate('Required within', required: true, value: _within, error: _errors['within'], onChanged: (d) => _set(() { _within = d; _errors.remove('within'); })),
          ]),
        ),
        SectionCard(
          title: 'Reference',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            EntryText('Indent placed by', _placedBy, required: true, error: _errors['placedBy']),
            EntryText('Site register serial no', _register, required: true, error: _errors['register']),
            EntryText('Sale order no', _order, required: true, error: _errors['order']),
          ]),
        ),
        _itemsCard(),
        SectionCard(
          title: 'Slip and remarks',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            EntryFile('Indent slip', required: true, file: _file, savedUrl: _savedFile, types: _types, error: _errors['file'], onChanged: (f) => _set(() { _file = f; _errors.remove('file'); })),
            EntryText('Remarks', _remarks, required: _id != null, lines: 3, error: _errors['remarks']),
          ]),
        ),
      ],
    );
  }

  Widget _itemsCard() => SectionCard(
        title: 'Items${_lines.isEmpty ? '' : ' (${_lines.length})'}',
        actionLabel: _lines.isEmpty ? null : 'Add item',
        onAction: _editLine,
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, l) in _lines.indexed) ...[
            if (i > 0) const RowLine(),
            ListTile(
              contentPadding: const EdgeInsets.only(left: 16, right: 4),
              title: Text('${i + 1}. ${l.name}', maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(['Use to ${l.location}', if (l.isAsset) 'fixed asset', if (l.note.isNotEmpty) l.note].join(', '), maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${plainNumber(l.qty)} ${l.unit}'.trim(), style: AppText.amount),
                IconButton(tooltip: 'Remove ${l.name}', onPressed: () => _removeLine(i), icon: Icon(Icons.delete_outline, size: 21, color: AppColors.textMuted)),
              ]),
              onTap: () => _editLine(i),
            ),
          ],
          if (_lines.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: OutlinedButton.icon(onPressed: _editLine, icon: const Icon(Icons.add, size: 20), label: const Text('Add item')),
            ),
          if (_errors['items'] case final e?)
            Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text(e, style: AppText.meta.copyWith(color: AppColors.danger))),
          if (_itemsBusy)
            Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('Loading the item list', style: AppText.meta))
          else if (_itemsError != null)
            Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('The item list could not be loaded. $_itemsError', style: AppText.meta.copyWith(color: AppColors.danger))),
        ]),
      );
}

/// One line: item, quantity, where it is used.
class _LineSheet extends StatefulWidget {
  final IndentLine? line;
  final List<Map<String, dynamic>> items;
  final List<String> places;
  final String? place; // of the line before: usually the same
  final String? problem;
  const _LineSheet({this.line, required this.items, required this.places, this.place, this.problem});
  @override
  State<_LineSheet> createState() => _LineSheetState();
}

class _LineSheetState extends State<_LineSheet> {
  late String? _code = widget.line?.code, _name = widget.line?.name, _place = widget.line?.location ?? widget.place;
  late String _unit = widget.line?.unit ?? '';
  late bool _asset = widget.line?.isAsset ?? false;
  late final _qty = TextEditingController(text: widget.line == null ? '' : plainNumber(widget.line!.qty));
  late final _note = TextEditingController(text: widget.line?.note);
  bool _tried = false;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _item() async {
    final i = await pickOne<Map<String, dynamic>>(context,
        title: 'Choose an item',
        items: widget.items,
        name: (i) => '${i['itemName'] ?? i['itemCode']}',
        sub: (i) => ['${i['itemDisplayCode'] ?? i['itemCode'] ?? ''}', if (i['unit'] != null) '${i['unit']}', if (i['isAsset'] == true) 'fixed asset'].join(', '),
        selected: (i) => i['itemCode'] == _code && (i['isAsset'] == true) == _asset,
        empty: widget.problem ?? 'No items in this category');
    if (i == null || !mounted) return;
    setState(() {
      _code = '${i['itemCode']}';
      _name = '${i['itemName'] ?? i['itemCode']}';
      _unit = '${i['unit'] ?? ''}';
      _asset = i['isAsset'] == true;
    });
  }

  Future<void> _where() async {
    final p = await pickOne<String>(context, title: 'Use to', items: widget.places, name: (p) => p, selected: (p) => p == _place,
        empty: widget.problem ?? 'This project has no "Use" location yet. It is added on the web, under Settings.');
    if (p != null && mounted) setState(() => _place = p);
  }

  void _done(bool next) {
    final q = double.tryParse(_qty.text.trim()) ?? 0;
    if (_code == null || q <= 0 || (_place ?? '').isEmpty) return setState(() => _tried = true);
    Navigator.pop(context, (IndentLine(code: _code!, name: _name!, unit: _unit, isAsset: _asset, qty: q, location: _place!, note: _note.text.trim()), next));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            Text(widget.line == null ? 'Add item' : 'Edit item', style: AppText.heading),
            const SizedBox(height: 14),
            EntryChoice('Item', required: true, value: _name, sub: _code, hint: 'Search by name or code', icon: Icons.search, error: _tried && _code == null ? 'Choose an item' : null, onTap: _item),
            EntryText('Quantity', _qty, required: true, number: true, suffix: _unit, error: _tried && (double.tryParse(_qty.text.trim()) ?? 0) <= 0 ? 'Write a quantity above 0' : null, onChanged: (_) { if (_tried) setState(() {}); }),
            EntryChoice('Use to', required: true, value: _place, hint: 'Where it is used', error: _tried && (_place ?? '').isEmpty ? 'Choose where it is used' : null, onTap: _where),
            EntryText('Note', _note, hint: 'Optional'),
            Row(children: [
              if (widget.line == null) ...[
                Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)), onPressed: () => _done(true), child: const Text('Add and next'))),
                const SizedBox(width: 10),
              ],
              Expanded(child: FilledButton(onPressed: () => _done(false), child: Text(widget.line == null ? 'Add' : 'Done'))),
            ]),
          ]),
        ),
      );
}
