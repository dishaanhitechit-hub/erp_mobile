import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/guide_content.dart';
import '../theme/app_theme.dart';

/// Smart Guide L1: first-visit tour card, "?" help sheet and inline hints.
/// The words come from [GuideContent].

String _tourKey(String screen) => 'guide_tour_${screen}_v${GuideContent.tourVersion}';

/// Bumped when someone taps "Show the tour again" so open tour cards re-check.
final ValueNotifier<int> _tourReset = ValueNotifier(0);

/// "?" button for a screen's app bar.
class GuideHelpButton extends StatelessWidget {
  final String screen;
  final GuideTopic topic;
  final String title;
  const GuideHelpButton({super.key, required this.screen, required this.topic, required this.title});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Help',
        icon: const Icon(Icons.help_outline_rounded, color: Colors.white),
        onPressed: () => showGuideHelp(context, screen: screen, topic: topic, title: title),
      );
}

Future<void> showGuideHelp(BuildContext context,
    {required String screen, required GuideTopic topic, required String title}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bgCard,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      maxChildSize: 0.92,
      builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(18, 14, 18, 24), children: [
        Center(
          child: Container(width: 40, height: 4,
              decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2))),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Icon(Icons.lightbulb_outline_rounded, color: AppColors.accent),
          const SizedBox(width: 8),
          Expanded(child: Text(title,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 6),
        Text(topic.purpose, style: TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 10),
        for (final s in topic.help) ...[
          const SizedBox(height: 10),
          Text(s.title, style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(s.body, style: TextStyle(color: AppColors.textSecondary, height: 1.4)),
        ],
        const SizedBox(height: 18),
        OutlinedButton.icon(
          icon: const Icon(Icons.replay_rounded),
          label: const Text('Show the tour again'),
          onPressed: () async {
            try {
              final p = await SharedPreferences.getInstance();
              await p.remove(_tourKey(screen));
            } catch (_) {}
            _tourReset.value++;
            if (c.mounted) Navigator.pop(c);
          },
        ),
      ]),
    ),
  );
}

/// First-visit tour: a small step-by-step card at the top of the screen.
/// Shown once per screen (remembered on the phone). Does not block the screen.
class GuideTourCard extends StatefulWidget {
  final String screen;
  final GuideTopic topic;
  const GuideTourCard({super.key, required this.screen, required this.topic});
  @override
  State<GuideTourCard> createState() => _GuideTourCardState();
}

class _GuideTourCardState extends State<GuideTourCard> {
  bool _show = false;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _check();
    _tourReset.addListener(_check);
  }

  @override
  void dispose() {
    _tourReset.removeListener(_check);
    super.dispose();
  }

  Future<void> _check() async {
    bool seen = true;
    try {
      final p = await SharedPreferences.getInstance();
      seen = p.getBool(_tourKey(widget.screen)) ?? false;
    } catch (_) {}
    if (mounted) setState(() { _show = !seen; _i = 0; });
  }

  Future<void> _finish() async {
    setState(() => _show = false);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_tourKey(widget.screen), true);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final steps = widget.topic.tour;
    if (!_show || steps.isEmpty) return const SizedBox.shrink();
    final s = steps[_i];
    final last = _i == steps.length - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.08),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.30)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.tips_and_updates_outlined, size: 18, color: AppColors.accent),
            const SizedBox(width: 6),
            Expanded(child: Text(s.title, style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700))),
            Text('${_i + 1}/${steps.length}', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            const SizedBox(width: 6),
          ]),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(s.body, style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.35)),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (!last) TextButton(onPressed: _finish, child: const Text('Skip')),
            TextButton(
              onPressed: last ? _finish : () => setState(() => _i++),
              child: Text(last ? 'Got it' : 'Next'),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Small muted hint line with an info icon.
class GuideHint extends StatelessWidget {
  final String text;
  final IconData icon;
  const GuideHint(this.text, {super.key, this.icon = Icons.info_outline_rounded});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 14, color: AppColors.textMuted),
          const SizedBox(width: 5),
          Expanded(child: Text(text, style: TextStyle(color: AppColors.textMuted, fontSize: 12))),
        ]),
      );
}
