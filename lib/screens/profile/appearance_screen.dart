import 'package:flutter/material.dart';
import '../../services/motion.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pp_widgets.dart';

/// Light, dark or like the phone, and a colour preset for each.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ThemeController.instance,
        builder: (context, _) {
          final t = ThemeController.instance;
          return Scaffold(
            appBar: const PPAppBar(title: 'Appearance'),
            body: ListView(children: [
              Material(
                color: AppColors.bgCard,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SectionHeading('Mode'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: SegmentedButton<ThemeChoice>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: ThemeChoice.light, label: Text('Light')),
                        ButtonSegment(value: ThemeChoice.dark, label: Text('Dark')),
                        ButtonSegment(value: ThemeChoice.system, label: Text('Like phone')),
                      ],
                      selected: {t.choice},
                      onSelectionChanged: (s) => t.setChoice(s.first),
                    ),
                  ),
                  if (t.choice == ThemeChoice.system)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Text('Changes together with your phone\'s dark mode, using the two presets chosen below.', style: AppText.sub),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              _Presets(title: 'Light presets', list: AppThemes.lights, chosen: t.lightPreset, active: t.value),
              const SizedBox(height: 8),
              _Presets(title: 'Dark presets', list: AppThemes.darks, chosen: t.darkPreset, active: t.value),
              const SizedBox(height: 8),
              Material(
                color: AppColors.bgCard,
                child: ValueListenableBuilder(
                  valueListenable: Motion.less,
                  builder: (_, less, __) => SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    title: const Text('Less motion'),
                    subtitle: const Text('Pages open without sliding and drawings stand still. Helps older phones and saves battery.'),
                    value: less,
                    onChanged: Motion.set,
                  ),
                ),
              ),
              SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
            ]),
          );
        },
      );
}

class _Presets extends StatelessWidget {
  final String title;
  final List<AppPalette> list;
  final AppPalette chosen, active;
  const _Presets({required this.title, required this.list, required this.chosen, required this.active});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.bgCard,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeading(title),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
            child: Column(children: [
              for (var r = 0; r < list.length; r += 3)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var c = r; c < r + 3; c++)
                    Expanded(child: c < list.length ? _Preset(list[c], chosen: list[c].id == chosen.id, active: list[c].id == active.id) : const SizedBox()),
                ]),
            ]),
          ),
        ]),
      );
}

/// A small screen drawn in the preset's own colours.
class _Preset extends StatelessWidget {
  final AppPalette p;
  final bool chosen, active;
  const _Preset(this.p, {required this.chosen, required this.active});

  Widget _bar(double w, Color c, {double h = 5}) => Container(width: w, height: h, color: c);

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: chosen,
        label: '${p.name} theme${active ? ', in use' : ''}',
        excludeSemantics: true,
        child: InkWell(
          onTap: () => ThemeController.instance.set(p),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(children: [
              Container(
                height: 116,
                clipBehavior: Clip.hardEdge,
                foregroundDecoration: BoxDecoration(
                  border: Border.all(color: chosen ? AppColors.accent : AppColors.divider, width: chosen ? 2 : 1),
                  borderRadius: BorderRadius.circular(6),
                ),
                decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(6)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    height: 24,
                    child: ColoredBox(
                      color: p.header,
                      child: CustomPaint(
                        painter: BlueprintPainter(const Color(0x40FFFFFF), p.motif),
                        child: Padding(padding: const EdgeInsets.only(left: 8), child: Align(alignment: Alignment.centerLeft, child: _bar(34, Colors.white))),
                      ),
                    ),
                  ),
                  for (final dot in [p.accent2, p.accent4])
                    Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(color: p.bgCard, border: Border(bottom: BorderSide(color: p.line))),
                      child: Row(children: [
                        Expanded(
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _bar(40, p.textPrimary),
                            const SizedBox(height: 4),
                            _bar(26, p.textMuted, h: 4),
                          ]),
                        ),
                        _bar(14, dot),
                      ]),
                    ),
                  const Spacer(),
                  Container(height: 16, margin: const EdgeInsets.fromLTRB(8, 0, 8, 8), decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(3))),
                ]),
              ),
              const SizedBox(height: 7),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (chosen) Padding(padding: const EdgeInsets.only(right: 3), child: Icon(Icons.check, size: 15, color: AppColors.accent)),
                Flexible(
                  child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppText.meta.copyWith(color: chosen ? AppColors.accent : AppColors.textSecondary, fontWeight: chosen ? FontWeight.w600 : null)),
                ),
              ]),
            ]),
          ),
        ),
      );
}
