import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../services/chat_files.dart';
import '../theme/app_theme.dart';
import 'action_kit.dart';
import 'pp_widgets.dart';

// The fields of the entry forms (Indent, DLR, daily report). One look for all:
// name above, box below, what is wrong under it in red.

/// A quantity the way it is typed: "50", "12.75". Never rounded.
String plainNumber(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

/// Name, box and error of one field.
class EntryField extends StatelessWidget {
  final String label;
  final bool required;
  final String? error, help;
  final Widget child;
  const EntryField({super.key, required this.label, this.required = false, this.error, this.help, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text.rich(
            TextSpan(text: label, children: [if (required) TextSpan(text: ' *', style: TextStyle(color: AppColors.danger))]),
            style: AppText.sub.copyWith(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 6),
          child,
          if (error != null || help != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(error ?? help!, style: AppText.meta.copyWith(color: error != null ? AppColors.danger : null)),
            ),
        ]),
      );
}

class EntryText extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool required, number;
  final String? error, hint, help, suffix;
  final int lines;
  final ValueChanged<String>? onChanged;
  const EntryText(this.label, this.controller,
      {super.key, this.required = false, this.number = false, this.error, this.hint, this.help, this.suffix, this.lines = 1, this.onChanged});

  @override
  Widget build(BuildContext context) => EntryField(
        label: label,
        required: required,
        error: error,
        help: help,
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          // a number is mostly replaced, not added to
          onTap: number ? () => controller.selection = TextSelection(baseOffset: 0, extentOffset: controller.text.length) : null,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 4,
          keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : lines > 1 ? TextInputType.multiline : null,
          inputFormatters: number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))] : null,
          textInputAction: lines > 1 ? TextInputAction.newline : TextInputAction.next,
          textCapitalization: TextCapitalization.sentences,
          style: AppText.body.copyWith(fontSize: 14.5),
          decoration: InputDecoration(
            hintText: hint,
            suffixText: suffix,
            enabledBorder: error == null ? null : OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: AppColors.danger)),
          ),
        ),
      );
}

/// A box that opens something to choose from.
class EntryChoice extends StatelessWidget {
  final String label;
  final String? value, sub, error, help;
  final String hint;
  final bool required, busy;
  final IconData icon;
  final VoidCallback? onTap, onClear;
  const EntryChoice(this.label,
      {super.key, this.value, this.sub, this.hint = 'Choose', this.required = false, this.busy = false, this.error, this.help, this.icon = Icons.expand_more, this.onTap, this.onClear});

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8), side: BorderSide(color: error != null ? AppColors.danger : AppColors.divider));
    return EntryField(
      label: label,
      required: required,
      error: error,
      help: help,
      child: Semantics(
        button: true,
        child: Material(
          color: AppColors.inputFill,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap == null ? null : () { FocusScope.of(context).unfocus(); onTap!(); },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                child: Row(children: [
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(value ?? hint, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: AppText.body.copyWith(fontSize: 14.5, color: value == null ? AppColors.textMuted : null)),
                      if (sub != null && value != null) Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.meta),
                    ]),
                  ),
                  if (busy)
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  else if (value != null && onClear != null)
                    InkResponse(onTap: onClear, radius: 20, child: Semantics(label: 'Clear $label', child: Icon(Icons.close, size: 20, color: AppColors.textMuted)))
                  else
                    Icon(icon, size: 21, color: AppColors.textMuted),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EntryDate extends StatelessWidget {
  final String label;
  final DateTime? value;
  final bool required;
  final String? error;
  final DateTime? first, last;
  final ValueChanged<DateTime> onChanged;
  const EntryDate(this.label, {super.key, required this.value, required this.onChanged, this.required = false, this.error, this.first, this.last});

  @override
  Widget build(BuildContext context) => EntryChoice(
        label,
        required: required,
        error: error,
        icon: Icons.calendar_today_outlined,
        hint: 'Choose a date',
        value: value == null ? null : DateFormat('EEE, d MMM yyyy').format(value!),
        onTap: () async {
          final now = DateTime.now();
          final from = first ?? DateTime(now.year - 2), to = last ?? DateTime(now.year + 3);
          var at = value ?? now;
          if (at.isBefore(from)) at = from;
          if (at.isAfter(to)) at = to;
          final d = await showDatePicker(context: context, initialDate: at, firstDate: from, lastDate: to);
          if (d != null) onChanged(d);
        },
      );
}

/// "09:00", the way the ERP keeps times. Shown as 9:00 AM.
class EntryTime extends StatelessWidget {
  final String label;
  final String value;
  final String? error;
  final ValueChanged<String> onChanged;
  const EntryTime(this.label, {super.key, required this.value, required this.onChanged, this.error});

  static TimeOfDay? parse(String v) {
    final p = v.split(':');
    final h = p.length < 2 ? null : int.tryParse(p[0]), m = p.length < 2 ? null : int.tryParse(p[1]);
    return h == null || m == null ? null : TimeOfDay(hour: h, minute: m);
  }

  static String show(String v) {
    final t = parse(v);
    return t == null ? '—' : DateFormat('h:mm a').format(DateTime(2000, 1, 1, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) => EntryChoice(
        label,
        error: error,
        icon: Icons.schedule_outlined,
        hint: 'Time',
        value: parse(value) == null ? null : show(value),
        onTap: () async {
          final t = await showTimePicker(context: context, initialTime: parse(value) ?? const TimeOfDay(hour: 9, minute: 0));
          if (t != null) onChanged('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
        },
      );
}

/// Two or three choices side by side.
class EntryPills extends StatelessWidget {
  final String label;
  final Map<String, String> options; // value → words
  final String? value, error;
  final bool required;
  final ValueChanged<String> onChanged;
  const EntryPills(this.label, {super.key, required this.options, required this.value, required this.onChanged, this.required = false, this.error});

  @override
  Widget build(BuildContext context) => EntryField(
        label: label,
        required: required,
        error: error,
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in options.entries)
            ChoiceChip(
              label: Text(o.value),
              labelStyle: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: o.key == value ? AppColors.onAccent : AppColors.textPrimary),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              selected: o.key == value,
              onSelected: (_) => onChanged(o.key),
            ),
        ]),
      );
}

/// Choose one of a long list, with search.
Future<T?> pickOne<T>(BuildContext context,
        {required String title, required List<T> items, required String Function(T) name, String? Function(T)? sub, bool Function(T)? selected, String empty = 'Nothing to choose from'}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PickSheet<T>(title: title, items: items, name: name, sub: sub, selected: selected, empty: empty),
    );

class _PickSheet<T> extends StatefulWidget {
  final String title, empty;
  final List<T> items;
  final String Function(T) name;
  final String? Function(T)? sub;
  final bool Function(T)? selected;
  const _PickSheet({required this.title, required this.items, required this.name, this.sub, this.selected, required this.empty});
  @override
  State<_PickSheet<T>> createState() => _PickSheetState<T>();
}

class _PickSheetState<T> extends State<_PickSheet<T>> {
  late final _words = [for (final i in widget.items) '${widget.name(i)} ${widget.sub?.call(i) ?? ''}'.toLowerCase()];
  late List<T> _shown = widget.items;

  void _search(String q) {
    final parts = q.toLowerCase().split(' ').where((w) => w.isNotEmpty).toList();
    setState(() => _shown = parts.isEmpty ? widget.items : [for (var i = 0; i < _words.length; i++) if (parts.every(_words[i].contains)) widget.items[i]]);
  }

  @override
  Widget build(BuildContext context) {
    final short = widget.items.length <= 8;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SheetHandle(),
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(widget.title, style: AppText.heading)),
          if (!short) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: SearchField(hint: 'Search ${widget.items.length}', onChanged: _search)),
          Flexible(
            fit: short ? FlexFit.loose : FlexFit.tight,
            child: _shown.isEmpty
                ? EmptyState(icon: Icons.search_off_outlined, title: widget.items.isEmpty ? widget.empty : 'No match')
                : ListView.builder(
                    shrinkWrap: short,
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: _shown.length,
                    itemBuilder: (c, i) {
                      final it = _shown[i], on = widget.selected?.call(it) ?? false, sub = widget.sub?.call(it);
                      return ListTile(
                        title: Text(widget.name(it)),
                        subtitle: sub == null || sub.isEmpty ? null : Text(sub),
                        trailing: on ? Icon(Icons.check, color: AppColors.accent) : null,
                        onTap: () => Navigator.pop(c, it),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

/// A photo or document that goes with a record.
class EntryFile extends StatelessWidget {
  final String label;
  final ChatFile? file;
  final String? savedUrl, error, help;
  final bool required;
  final Set<String> types;
  final ValueChanged<ChatFile?> onChanged;
  const EntryFile(this.label,
      {super.key, required this.file, this.savedUrl, required this.onChanged, required this.types, this.required = false, this.error, this.help});

  Future<void> _pick(BuildContext context) async {
    final m = ScaffoldMessenger.of(context);
    final from = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHandle(),
          for (final (i, icon, text) in const [
            (0, Icons.photo_camera_outlined, 'Take a photo'),
            (1, Icons.photo_library_outlined, 'Choose a photo'),
            (2, Icons.description_outlined, 'Choose a document'),
          ])
            ListTile(leading: Icon(icon, color: AppColors.accent), title: Text(text), onTap: () => Navigator.pop(c, i)),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (from == null) return;
    try {
      final f = switch (from) {
        0 => (await ChatFiles.takePhoto(-1)).firstOrNull,
        1 => await ChatFiles.onePhoto(),
        _ => (await ChatFiles.documents()).firstOrNull,
      };
      if (f == null) return;
      final wrong = !types.contains(extensionOf(f.name)) ? 'Choose a ${types.map((t) => t.toUpperCase()).join(', ')} file' : f.size > chatFileLimit ? 'The file is larger than ${chatFileLimit >> 20} MB' : null;
      if (wrong != null) {
        m.showSnackBar(SnackBar(content: Text(wrong)));
        return;
      }
      onChanged(f);
    } on PlatformException catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.code.contains('camera_access') ? 'Allow the camera for Edox in the phone\'s settings.' : 'The file could not be read.')));
    }
  }

  @override
  Widget build(BuildContext context) => EntryChoice(
        label,
        required: required,
        error: error,
        help: help,
        icon: Icons.attach_file,
        hint: 'Photo or document',
        value: file?.name ?? (savedUrl != null ? 'File attached' : null),
        sub: file != null ? fileSize(file!.size) : 'Tap to replace it',
        onTap: () => _pick(context),
        onClear: file == null ? null : () => onChanged(null),
      );
}

/// Page of an entry form: the fields scroll, the buttons stay. Leaving with
/// something unsaved asks first.
class EntryPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool dirty, busy;
  final List<Widget> children;
  final Widget? bottom;
  final ScrollController? scroll;
  final List<Widget> actions;
  const EntryPage({super.key, required this.title, this.subtitle, required this.dirty, this.busy = false, required this.children, this.bottom, this.scroll, this.actions = const []});

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !dirty && !busy,
        onPopInvokedWithResult: (done, _) async {
          if (done || busy) return;
          final nav = Navigator.of(context);
          if (await confirmAction(context, title: 'Leave without saving?', message: 'What you entered here will be lost.', yes: 'Leave', danger: true)) nav.pop();
        },
        child: Scaffold(
          appBar: PPAppBar(title: title, subtitle: subtitle, actions: actions),
          body: Column(children: [
            SizedBox(height: 2, child: busy ? const LinearProgressIndicator(minHeight: 2) : null),
            Expanded(
              child: AbsorbPointer(
                absorbing: busy,
                child: ListView(
                  controller: scroll,
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.only(bottom: 24),
                  children: children,
                ),
              ),
            ),
            if (bottom != null) BottomBar(child: bottom!),
          ]),
        ),
      );
}

/// Bar of buttons at the foot of a page.
class BottomBar extends StatelessWidget {
  final Widget child;
  const BottomBar({super.key, required this.child});
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: AppColors.bgCard, border: Border(top: BorderSide(color: AppColors.divider))),
        child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10), child: child)),
      );
}
