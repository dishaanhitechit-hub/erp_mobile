import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../services/chat_files.dart';
import '../../services/record_changes.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/action_kit.dart';
import '../../widgets/entry_form.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';

double _r2(double v) => (v * 100).round() / 100;

/// Hours of one day's work: the same sums as the web and the server.
class WorkTime {
  final String start, finish;
  final double lunch, bonus;
  const WorkTime({this.start = '09:00', this.finish = '17:00', this.lunch = 1, this.bonus = 0});

  double get worked {
    final s = EntryTime.parse(start), f = EntryTime.parse(finish);
    if (s == null || f == null) return 0;
    final min = f.hour * 60 + f.minute - s.hour * 60 - s.minute;
    return min <= 0 ? 0 : _r2(math.max(0, min / 60 - lunch));
  }

  double get total => _r2(worked + bonus);

  String? get problem {
    final s = EntryTime.parse(start), f = EntryTime.parse(finish);
    if (s == null || f == null) return 'Set the start and the finish time';
    if (f.hour * 60 + f.minute <= s.hour * 60 + s.minute) return 'The finish time must be after the start';
    return worked <= 0 ? 'Lunch takes the whole time' : null;
  }

  WorkTime copy({String? start, String? finish, double? lunch, double? bonus}) =>
      WorkTime(start: start ?? this.start, finish: finish ?? this.finish, lunch: lunch ?? this.lunch, bonus: bonus ?? this.bonus);
}

/// One worker's line.
class DlrLine {
  final Object? id, manId; // manId: the worker, id: the saved line
  final String code, name, category;
  final WorkTime time;
  final double mes;
  const DlrLine({this.id, required this.manId, this.code = '', required this.name, this.category = '', required this.time, this.mes = 0});

  double get mesHours => math.min(mes, time.total);
  double get supl => _r2(math.max(0, time.total - mesHours));

  static double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

  static DlrLine fromRecord(Map r) => DlrLine(
        id: r['id'], manId: r['manId'],
        code: '${r['manCode'] ?? ''}', name: '${r['fullName'] ?? ''}', category: '${r['category'] ?? ''}',
        time: WorkTime(start: '${r['startTime'] ?? ''}', finish: '${r['finishTime'] ?? ''}', lunch: _n(r['lunchHour']), bonus: _n(r['bonusHour'])),
        mes: _n(r['mes']),
      );

  DlrLine copy({WorkTime? time, double? mes}) => DlrLine(id: id, manId: manId, code: code, name: name, category: category, time: time ?? this.time, mes: mes ?? this.mes);

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'manId': manId ?? '', 'manCode': code, 'fullName': name, 'category': category,
        'startTime': time.start, 'finishTime': time.finish, 'lunchHour': time.lunch, 'workingHour': time.worked,
        'bonusHour': time.bonus, 'totalWorkingHr': time.total, 'mes': mesHours, 'supl': supl,
      };
}

/// New daily labour report, or one that is still a draft or was sent back.
class DlrForm extends StatefulWidget {
  final int? id;
  const DlrForm({super.key, this.id});
  @override
  State<DlrForm> createState() => _DlrFormState();
}

class _DlrFormState extends State<DlrForm> {
  final _api = ApiService.instance;
  static const _types = {'pdf', 'xls', 'xlsx', 'jpg', 'jpeg', 'png'};

  late int? _id = widget.id; // set after the first save, so a second try does not add another DLR
  String? _no, _savedFile, _loadError;
  DateTime? _date = DateTime.now();
  int? _supplierId, _orderId;
  String? _supplierName;
  late final _by = TextEditingController(text: widget.id == null ? _api.userName : '');
  final _verified = TextEditingController();
  List<DlrLine> _lines = [];
  ChatFile? _file;

  List<Map<String, dynamic>> _suppliers = [], _orders = [], _workers = [];
  bool _suppliersBusy = true, _workersBusy = false, _loading = false, _saving = false, _dirty = false, _saved = false;
  String? _suppliersError, _workersError;
  Map<String, String> _errors = {};
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _by.addListener(_typed);
    _verified.addListener(_typed);
    _loadSuppliers();
    if (widget.id != null) _load();
  }

  @override
  void dispose() {
    _by.dispose();
    _verified.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _texts() => '${_by.text}\n${_verified.text}';
  late String _textsBefore = _texts();
  bool _filling = false;
  void _typed() {
    if (!_filling && !_dirty && _texts() != _textsBefore) setState(() => _dirty = true);
  }

  void _set(VoidCallback f) => setState(() { f(); _dirty = true; });

  Future<void> _loadSuppliers() async {
    setState(() { _suppliersBusy = true; _suppliersError = null; });
    try {
      final d = await _api.get('/master/supplier/list', params: {'hasLedger': 'true'});
      if (mounted) setState(() => _suppliers = RecordUtils.extractList(d));
    } on ApiException catch (e) {
      if (mounted) setState(() => _suppliersError = e.message);
    } finally {
      if (mounted) setState(() => _suppliersBusy = false);
    }
  }

  Future<void> _load() async {
    setState(() { _loading = true; _loadError = null; });
    try {
      final d = await _api.get('/resource/dlr/details/${widget.id}', projectScoped: false);
      final r = d is List ? (d.isEmpty ? null : d.first) : d;
      if (r is! Map) throw ApiException('This DLR was not found.', 404);
      if (!mounted) return;
      _filling = true;
      _by.text = '${r['reportBy'] ?? ''}';
      _verified.text = '${r['verifiedBy'] ?? ''}';
      _filling = false;
      _textsBefore = _texts();
      setState(() {
        _no = '${r['dlrNo'] ?? ''}';
        _date = DateTime.tryParse('${r['dlrDate'] ?? ''}');
        _supplierId = (r['supplierId'] as num?)?.toInt();
        _supplierName = r['supplierName'] as String?;
        _orderId = (r['orderId'] as num?)?.toInt();
        final f = '${r['scanCopy'] ?? ''}';
        _savedFile = f.isEmpty ? null : f;
        _lines = [for (final i in (r['items'] as List? ?? []).whereType<Map>()) DlrLine.fromRecord(i)];
      });
      _loadOfSupplier();
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Workers and orders of the chosen supplier.
  Future<void> _loadOfSupplier() async {
    final of = _supplierId;
    if (of == null) return;
    setState(() { _workersBusy = true; _workersError = null; _workers = []; _orders = []; });
    try {
      final r = await Future.wait([
        _api.get('/resource/dlr/labour-by-supplier/$of', projectScoped: false),
        _api.get('/resource/dlr/pw-orders-by-supplier/$of').catchError((_) => <dynamic>[]), // the order is optional
      ]);
      if (!mounted || of != _supplierId) return;
      setState(() {
        _workers = RecordUtils.extractList(r[0]);
        _orders = RecordUtils.extractList(r[1] is Map ? (r[1] as Map)['orders'] : r[1]);
      });
    } on ApiException catch (e) {
      if (mounted && of == _supplierId) setState(() => _workersError = e.message);
    } finally {
      if (mounted && of == _supplierId) setState(() => _workersBusy = false);
    }
  }

  static String _nameOf(Map s) => '${s['supplierName'] ?? ''}${s['supplierCode'] != null ? ' (${s['supplierCode']})' : ''}';

  Future<void> _pickSupplier() async {
    if (_suppliersError != null) await _loadSuppliers();
    if (!mounted) return;
    final s = await pickOne<Map<String, dynamic>>(context, title: 'Choose a supplier', items: _suppliers, name: _nameOf,
        selected: (s) => s['supplierId'] == _supplierId, empty: _suppliersError ?? 'No supplier with a linked vendor in this project');
    if (s == null || s['supplierId'] == _supplierId || !mounted) return;
    if (_lines.isNotEmpty && !await confirmAction(context, title: 'Change the supplier?', message: 'The ${_lines.length} workers added belong to the other supplier and will be removed.', yes: 'Change')) return;
    if (!mounted) return;
    _set(() {
      _supplierId = (s['supplierId'] as num).toInt();
      _supplierName = _nameOf(s);
      _orderId = null;
      _lines = [];
      _errors.remove('supplier');
    });
    _loadOfSupplier();
  }

  Future<void> _pickOrder() async {
    final o = await pickOne<Map<String, dynamic>>(context, title: 'Choose an order', items: _orders, name: (o) => '${o['orderNo']}',
        selected: (o) => o['id'] == _orderId, empty: 'This supplier has no approved service order in this project');
    if (o != null && mounted) _set(() => _orderId = (o['id'] as num).toInt());
  }

  Future<void> _addWorkers() async {
    if (_supplierId == null) return setState(() => _errors = {..._errors, 'supplier': 'Choose the supplier first'});
    if (_workersError != null) await _loadOfSupplier();
    if (!mounted) return;
    final have = {for (final l in _lines) '${l.manId}'};
    final picked = await Navigator.push<List<DlrLine>>(
      context,
      MaterialPageRoute(
        builder: (_) => WorkersPage(
          supplierId: _supplierId!,
          workers: [
            for (final w in _workers)
              if (!have.contains('${w['manId']}'))
                DlrLine(manId: w['manId'], code: '${w['manCode'] ?? ''}', name: '${w['fullName'] ?? ''}', category: '${w['category'] ?? ''}', time: const WorkTime()),
          ],
          none: _workersError ?? (_workers.isEmpty ? 'No workers are registered for this supplier. They are added on the web, under Labour ID.' : 'All workers of this supplier are in the report already.'),
        ),
      ),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    _set(() { _lines = [..._lines, ...picked]; _errors.remove('lines'); });
  }

  /// New times for several workers at once.
  Future<void> _changeTimes() async {
    final picked = await Navigator.push<List<DlrLine>>(context,
        MaterialPageRoute(builder: (_) => WorkersPage(supplierId: _supplierId ?? 0, workers: _lines, change: true, none: '')));
    if (picked == null || !mounted) return;
    final now = {for (final p in picked) _key(p): p};
    _set(() => _lines = [for (final l in _lines) now[_key(l)] ?? l]);
  }

  static String _key(DlrLine l) => '${l.id}/${l.manId}';

  Future<void> _editLine(int i) async {
    final r = await showModalBottomSheet<DlrLine>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _WorkerSheet(_lines[i]));
    if (r != null && mounted) _set(() => _lines = [..._lines]..[i] = r);
  }

  void _remove(int i) {
    final gone = _lines[i];
    _set(() => _lines = [..._lines]..removeAt(i));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${gone.name} removed'),
        action: SnackBarAction(label: 'Undo', onPressed: () { if (mounted) _set(() => _lines = [..._lines]..insert(i.clamp(0, _lines.length), gone)); }),
      ));
  }

  Future<void> _save({required bool submit}) async {
    FocusScope.of(context).unfocus();
    final bad = _lines.where((l) => l.time.problem != null).firstOrNull;
    final wrong = {
      if (_date == null) 'date': 'Choose the date',
      if (_supplierId == null) 'supplier': 'Choose a supplier',
      if (_lines.isEmpty) 'lines': 'Add the workers of the day' else if (bad != null) 'lines': '${bad.name}: ${bad.time.problem}',
    };
    setState(() => _errors = wrong);
    final m = ScaffoldMessenger.of(context), nav = Navigator.of(context);
    if (wrong.isNotEmpty) {
      m
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(wrong.values.first)));
      if (wrong.keys.any((k) => k != 'lines')) _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      return;
    }
    if (submit && !await confirmAction(context, title: 'Submit this DLR?', message: '${_lines.length} workers. It goes for approval and cannot be changed after that.', yes: 'Submit')) return;
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      if (_dirty || _id == null) await _store();
      if (submit) {
        await _api.post('/resource/dlr/submit/$_id');
        RecordChanges.tell('dlr');
      }
      m
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(submit ? '${_no ?? 'DLR'} submitted for approval' : '${_no ?? 'DLR'} saved as draft')));
      _dirty = false;
      nav.pop();
    } on ApiException catch (e) {
      m
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 6),
          content: Text(e.code == 408 && _id == null
              ? 'No answer from the server. Look in the list before saving again: the DLR may already be there.'
              : _saved && submit ? 'Saved as draft, but not submitted. ${e.message}' : e.message),
          backgroundColor: AppColors.danger,
        ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _store() async {
    final d = await _api.uploadFiles(
      _id == null ? '/resource/dlr/create' : '/resource/dlr/edit/$_id',
      method: _id == null ? 'POST' : 'PUT',
      fields: {
        'projectCode': _api.projectCode ?? '',
        'dlrDate': isoDay(_date!),
        'vendorId': '$_supplierId', // the server's name for the supplier
        'orderId': '${_orderId ?? ''}',
        'reportBy': _by.text.trim(),
        'verifiedBy': _verified.text.trim(),
        'items': jsonEncode([for (final l in _lines) l.toJson()]),
      },
      files: [if (_file != null) ('scanCopy', _file!.path)],
      names: {if (_file != null) _file!.path: _file!.name},
    );
    final r = d is List && d.isNotEmpty ? d.first : d;
    if (r is Map) {
      _id = (r['id'] as num?)?.toInt() ?? _id;
      _no = '${r['dlrNo'] ?? _no ?? ''}';
      if (r['scanCopy'] is String) _savedFile = r['scanCopy'] as String;
    }
    _file = null;
    _dirty = false;
    _saved = true;
    _textsBefore = _texts();
    RecordChanges.tell('dlr');
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.id == null ? 'New DLR' : 'Edit ${_no ?? 'DLR'}';
    if (_loading || _loadError != null) {
      return Scaffold(
        appBar: PPAppBar(title: title),
        body: _loading ? const SkeletonRows(rows: 8) : LoadFailed(what: 'the DLR', message: _loadError, onRetry: _load),
      );
    }
    final order = _orders.where((o) => o['id'] == _orderId).firstOrNull;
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
          title: 'Labour report',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            EntryDate('Date', required: true, value: _date, last: DateTime.now(), error: _errors['date'], onChanged: (d) => _set(() { _date = d; _errors.remove('date'); })),
            EntryChoice('Supplier', required: true, value: _supplierName, busy: _suppliersBusy, hint: 'Choose a supplier', error: _errors['supplier'], onTap: _suppliersBusy ? null : _pickSupplier),
            EntryChoice('Order no', value: order == null ? (_orderId == null ? null : 'Order $_orderId') : '${order['orderNo']}',
                hint: _supplierId == null ? 'Choose the supplier first' : 'Optional', onTap: _supplierId == null || _workersBusy ? null : _pickOrder, onClear: () => _set(() => _orderId = null)),
            EntryText('Report by', _by),
            EntryText('Verified by', _verified),
          ]),
        ),
        _workersCard(),
        SectionCard(
          title: 'Scan copy',
          child: EntryFile('Signed sheet', file: _file, savedUrl: _savedFile, types: _types, help: 'Optional', onChanged: (f) => _set(() => _file = f)),
        ),
      ],
    );
  }

  Widget _workersCard() {
    double sum(double Function(DlrLine) f) => _r2(_lines.fold(0, (a, l) => a + f(l)));
    return SectionCard(
      title: 'Workers${_lines.isEmpty ? '' : ' (${_lines.length})'}',
      actionLabel: _lines.isEmpty ? null : 'Add workers',
      onAction: _addWorkers,
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_lines.isNotEmpty) ...[
          FigureStrip([
            ('Working hours', plainNumber(sum((l) => l.time.worked)), null, null),
            ('Bonus hours', plainNumber(sum((l) => l.time.bonus)), null, null),
            ('Total hours', plainNumber(sum((l) => l.time.total)), null, null),
          ]),
          Divider(height: 1, color: AppColors.divider),
        ],
        for (final (i, l) in _lines.indexed) ...[
          if (i > 0) const RowLine(),
          ListTile(
            key: ValueKey(_key(l)),
            contentPadding: const EdgeInsets.only(left: 16, right: 4),
            title: Text(l.name.isEmpty ? l.code : l.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              l.time.problem ?? '${EntryTime.show(l.time.start)} to ${EntryTime.show(l.time.finish)}${l.category.isEmpty ? '' : ', ${l.category}'}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: l.time.problem == null ? null : AppText.meta.copyWith(color: AppColors.danger),
            ),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('${plainNumber(l.time.total)} h', style: AppText.amount),
              IconButton(tooltip: 'Remove ${l.name}', onPressed: () => _remove(i), icon: Icon(Icons.delete_outline, size: 21, color: AppColors.textMuted)),
            ]),
            onTap: () => _editLine(i),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: _lines.isEmpty
              ? OutlinedButton.icon(onPressed: _workersBusy ? null : _addWorkers, icon: const Icon(Icons.group_add_outlined, size: 20), label: Text(_workersBusy ? 'Loading workers' : 'Add workers'))
              : Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _changeTimes, icon: const Icon(Icons.schedule_outlined, size: 19), label: const Text('Change time for several'))),
        ),
        if (_errors['lines'] ?? _workersError case final e?)
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text(e, style: AppText.meta.copyWith(color: AppColors.danger))),
      ]),
    );
  }
}

/// Start, finish, lunch and bonus.
class _TimeFields extends StatelessWidget {
  final WorkTime time;
  final ValueChanged<WorkTime> onChanged;
  const _TimeFields({required this.time, required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: EntryTime('Start', value: time.start, onChanged: (v) => onChanged(time.copy(start: v)))),
          const SizedBox(width: 10),
          Expanded(child: EntryTime('Finish', value: time.finish, onChanged: (v) => onChanged(time.copy(finish: v)))),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _Hours('Lunch hours', time.lunch, (v) => onChanged(time.copy(lunch: v)))),
          const SizedBox(width: 10),
          Expanded(child: _Hours('Bonus hours', time.bonus, (v) => onChanged(time.copy(bonus: v)))),
        ]),
      ]);
}

/// Hours in steps of a quarter, or typed.
class _Hours extends StatefulWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  const _Hours(this.label, this.value, this.onChanged);
  @override
  State<_Hours> createState() => _HoursState();
}

class _HoursState extends State<_Hours> {
  late final _c = TextEditingController(text: plainNumber(widget.value));

  @override
  void didUpdateWidget(_Hours old) {
    super.didUpdateWidget(old);
    if ((double.tryParse(_c.text) ?? 0) != widget.value) _c.text = plainNumber(widget.value);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EntryText(widget.label, _c, number: true, suffix: 'h',
      onChanged: (t) => widget.onChanged((double.tryParse(t) ?? 0).clamp(0, 24).toDouble()));
}

/// One worker's times.
class _WorkerSheet extends StatefulWidget {
  final DlrLine line;
  const _WorkerSheet(this.line);
  @override
  State<_WorkerSheet> createState() => _WorkerSheetState();
}

class _WorkerSheetState extends State<_WorkerSheet> {
  late WorkTime _time = widget.line.time;
  late double _mes = widget.line.mes;

  @override
  Widget build(BuildContext context) {
    final now = widget.line.copy(time: _time, mes: _mes);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SheetHandle(),
          Text(widget.line.name, style: AppText.heading),
          Text([widget.line.code, widget.line.category].where((s) => s.isNotEmpty).join(', '), style: AppText.sub),
          const SizedBox(height: 14),
          _TimeFields(time: _time, onChanged: (t) => setState(() => _time = t)),
          _Hours('MES hours', _mes, (v) => setState(() => _mes = v)),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(_time.problem ?? 'Total ${plainNumber(_time.total)} h: MES ${plainNumber(now.mesHours)} h, SUPL ${plainNumber(now.supl)} h',
                style: AppText.sub.copyWith(color: _time.problem == null ? null : AppColors.danger)),
          ),
          FilledButton(onPressed: _time.problem != null ? null : () => Navigator.pop(context, now.copy(mes: now.mesHours)), child: const Text('Done')),
        ]),
      ),
    );
  }
}

/// Tick workers and give them one time. For adding, and with [change] for
/// changing the times of workers already in the report.
class WorkersPage extends StatefulWidget {
  final int supplierId;
  final List<DlrLine> workers;
  final bool change;
  final String none;
  const WorkersPage({super.key, required this.supplierId, required this.workers, this.change = false, required this.none});
  @override
  State<WorkersPage> createState() => _WorkersPageState();
}

class _WorkersPageState extends State<WorkersPage> {
  late WorkTime _time = widget.change && widget.workers.isNotEmpty ? widget.workers.first.time : const WorkTime();
  final _on = <DlrLine>{};
  String _q = '';
  bool _reading = false;
  String? _sheet; // what was read from the labour sheet

  List<DlrLine> get _shown => _q.isEmpty ? widget.workers : [for (final w in widget.workers) if (SearchScope.hits('${w.name} ${w.code} ${w.category}', _q)) w];

  /// Ticks the workers named on a photo or PDF of the labour sheet.
  Future<void> _read() async {
    final m = ScaffoldMessenger.of(context);
    final f = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHandle(),
          ListTile(leading: Icon(Icons.photo_camera_outlined, color: AppColors.accent), title: const Text('Photograph the sheet'), onTap: () => Navigator.pop(c, 0)),
          ListTile(leading: Icon(Icons.photo_library_outlined, color: AppColors.accent), title: const Text('Choose a photo'), onTap: () => Navigator.pop(c, 1)),
          ListTile(leading: Icon(Icons.picture_as_pdf_outlined, color: AppColors.accent), title: const Text('Choose a PDF'), onTap: () => Navigator.pop(c, 2)),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (f == null) return;
    try {
      final file = switch (f) { 0 => (await ChatFiles.takePhoto(-1)).firstOrNull, 1 => await ChatFiles.onePhoto(), _ => (await ChatFiles.documents()).firstOrNull };
      if (file == null || !mounted) return;
      if (!const {'pdf', 'jpg', 'jpeg', 'png', 'webp'}.contains(extensionOf(file.name))) throw ApiException('Choose a photo or a PDF', 400);
      setState(() => _reading = true);
      final d = await ApiService.instance.uploadFiles('/resource/dlr/labour-sheet-match/${widget.supplierId}', files: [('file', file.path)], names: {file.path: file.name});
      if (!mounted || d is! Map) return;
      final ids = {for (final x in (d['matched'] as List? ?? []).whereType<Map>()) '${x['manId']}'};
      final missing = [for (final u in (d['unmatched'] as List? ?? [])) '$u'];
      setState(() {
        _on
          ..clear()
          ..addAll(widget.workers.where((w) => ids.contains('${w.manId}')));
        _sheet = '${d['totalNames'] ?? 0} names on the sheet, ${_on.length} ticked here.${missing.isEmpty ? '' : ' Not found: ${missing.join(', ')}.'}${d['warning'] != null ? ' ${d['warning']}' : ''}';
      });
    } on ApiException catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      m.showSnackBar(const SnackBar(content: Text('The file could not be read.')));
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown, all = shown.isNotEmpty && shown.every(_on.contains);
    return Scaffold(
      appBar: PPAppBar(title: widget.change ? 'Change time' : 'Add workers', subtitle: '${_on.length} of ${widget.workers.length} chosen'),
      body: widget.workers.isEmpty
          ? EmptyState(icon: Icons.groups_outlined, title: 'No workers to add', message: widget.none)
          : Column(children: [
              if (_reading) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: CustomScrollView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, slivers: [
                  SliverToBoxAdapter(
                    child: SectionCard(
                      title: 'Time for all chosen',
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _TimeFields(time: _time, onChanged: (t) => setState(() => _time = t)),
                        Text(_time.problem ?? 'Total ${plainNumber(_time.total)} hours each', style: AppText.sub.copyWith(color: _time.problem == null ? null : AppColors.danger)),
                      ]),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Material(
                      color: AppColors.bgCard,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SectionHeading('Workers', actionLabel: all ? 'Clear all' : 'Choose all', onAction: () => setState(() => all ? _on.removeAll(shown) : _on.addAll(shown))),
                        if (widget.workers.length > 6)
                          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: SearchField(hint: 'Search name, code or category', onChanged: (v) => setState(() => _q = v.trim().toLowerCase()))),
                        if (!widget.change)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(onPressed: _reading ? null : _read, icon: const Icon(Icons.document_scanner_outlined, size: 19), label: Text(_reading ? 'Reading the sheet' : 'Tick from a labour sheet')),
                            ),
                          ),
                        if (_sheet != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(_sheet!, style: AppText.sub)),
                      ]),
                    ),
                  ),
                  SliverList.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final w = shown[i], on = _on.contains(w);
                      return Material(
                        color: AppColors.bgCard,
                        child: CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          value: on,
                          onChanged: (_) => setState(() => on ? _on.remove(w) : _on.add(w)),
                          title: Text(w.name.isEmpty ? w.code : w.name),
                          subtitle: Text([
                            w.code, w.category,
                            if (widget.change) '${EntryTime.show(w.time.start)} to ${EntryTime.show(w.time.finish)}',
                          ].where((s) => s.isNotEmpty).join(', ')),
                        ),
                      );
                    },
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                ]),
              ),
              BottomBar(
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _on.isEmpty || _time.problem != null
                        ? null
                        // as on the web: a new time starts again with no MES hours
                        : () => Navigator.pop(context, [for (final w in widget.workers) if (_on.contains(w)) w.copy(time: _time, mes: 0)]),
                    child: Text(_on.isEmpty ? 'Choose workers' : widget.change ? 'Change ${_on.length} worker${_on.length == 1 ? '' : 's'}' : 'Add ${_on.length} worker${_on.length == 1 ? '' : 's'}'),
                  ),
                ),
              ),
            ]),
    );
  }
}
