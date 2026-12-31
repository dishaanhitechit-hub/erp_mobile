import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/access_control.dart';
import '../../config/api.dart';
import '../../services/api_service.dart';
import '../../services/offline_store.dart';
import '../../services/offline_sync.dart';
import '../../services/quick_access.dart';
import '../../theme/app_theme.dart';
import '../../widgets/bridge_art.dart';
import '../../widgets/edox.dart';
import '../../widgets/pp_widgets.dart';
import '../common/privacy_policy_screen.dart';
import '../project/project_picker.dart';
import 'appearance_screen.dart';
import 'live_modules_screen.dart';
import 'photo_view_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = ApiService.instance;
    return ListenableBuilder(
      listenable: api,
      builder: (context, _) {
        final name = api.userName;
        final p = api.currentProject;
        final editable = LiveModules.all.where((m) => m.available && m.canEdit).length;
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              color: AppColors.header,
              padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 20, 16, 20),
              child: Row(children: [
                Semantics(
                  button: true,
                  label: 'View profile photo',
                  child: GestureDetector(
                    onTap: () => showProfilePhoto(context),
                    child: const Hero(tag: 'profile-photo', child: UserAvatar(radius: 34)),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 19, height: 1.25, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(Roles.label(api.userRole), style: const TextStyle(color: Color(0xC4FFFFFF), fontSize: 13.5)),
                    if (_birthday(api.currentUser?['dateOfBirth']) case final d?)
                      Text('Birthday $d', style: const TextStyle(color: Color(0xC4FFFFFF), fontSize: 13)),
                  ]),
                ),
              ]),
            ),
            const _LiveCard(),
            _card([
              _tile(Icons.apartment_outlined, 'Current project',
                  p == null ? 'Not selected' : '${p['projectCode']}, ${p['projectName'] ?? ''}',
                  onTap: () => showProjectPicker(context)),
              _tile(Icons.verified_user_outlined, 'Your access', '${Roles.label(api.userRole)}, ${editable == 0 ? 'view only on mobile' : 'you can enter data in $editable module${editable == 1 ? '' : 's'}'}'),
              ValueListenableBuilder(
                valueListenable: ThemeController.instance,
                builder: (context, theme, _) => _tile(
                  Icons.palette_outlined, 'Appearance',
                  ThemeController.instance.choice == ThemeChoice.system ? '${theme.name}, like phone' : theme.name,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppearanceScreen())),
                ),
              ),
            ]),
            const _OfflineCard(),
            _card([
              _tile(Icons.privacy_tip_outlined, 'Privacy policy', 'What the app collects and why', onTap: () => PrivacyPolicyScreen.open(context)),
              _tile(Icons.info_outline, 'App version', ApiConfig.appVersion),
              _tile(Icons.logout_outlined, 'Log out', null, danger: true, onTap: () async {
                final unsent = Outbox.instance.items.length;
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Log out?'),
                    content: Text([
                      if (unsent > 0) '$unsent message${unsent == 1 ? ' has' : 's have'} not been sent yet and will be lost.',
                      'Offline copies on this phone are removed.',
                    ].join(' ')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                      TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Log out')),
                    ],
                  ),
                );
                if (ok != true) return;
                await api.logout();
                await ModuleUse.instance.clear();
                if (context.mounted) {
                  Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil('/login', (_) => false);
                }
              }),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
              child: Column(children: [
                EdoxLogo(width: 92, ink: AppColors.textPrimary),
                const SizedBox(height: 8),
                EdoxTagline(color: AppColors.textMuted, size: 8.5),
              ]),
            ),
            if (!AccessControl.allowEdit)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                child: Text('Indent, DLR, Daily Progress and Job Achievement can be entered here. Everything else is view only on the phone.',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              ),
          ],
        );
      },
    );
  }

  /// "22 December", never the year.
  static String? _birthday(dynamic v) {
    final d = DateTime.tryParse('${v ?? ''}');
    return d == null ? null : DateFormat('d MMMM').format(d);
  }

  Widget _card(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.bgCard,
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const RowLine(indent: 54), children[i]],
          ]),
        ),
      );

  Widget _tile(IconData icon, String title, String? subtitle, {VoidCallback? onTap, bool danger = false}) => ListTile(
        onTap: onTap,
        minLeadingWidth: 22,
        leading: Icon(icon, color: danger ? AppColors.danger : AppColors.accent, size: 22),
        title: Text(title, style: danger ? AppText.title.copyWith(color: AppColors.danger, fontWeight: FontWeight.w500) : null),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: onTap == null ? null : Icon(Icons.chevron_right, color: AppColors.textMuted, size: 20),
      );
}

/// How much of the ERP is live on mobile, and how much of it is yours.
class _LiveCard extends StatelessWidget {
  const _LiveCard();

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.push(context, MaterialPageRoute(builder: (_) => const LiveModulesScreen()));
    return SectionCard(
      title: 'Modules on mobile',
      actionLabel: 'See all',
      onAction: open,
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: open,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _figure(LiveModules.live, 'Live', AppColors.success),
              _figure(LiveModules.mine, 'You can open', null),
              _figure(LiveModules.soon.length, 'Coming soon', AppColors.warning),
            ]),
          ),
          const SizedBox(height: 12),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: LiveBar()),
        ]),
      ),
    );
  }

  Widget _figure(int n, String label, Color? color) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CountUp(n, style: AppText.hero.copyWith(fontSize: 26, color: color)),
          const SizedBox(height: 2),
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.sub),
        ]),
      );
}

/// Things the server refused: why, with Retry / Delete for each.
class _NotSentBox extends StatelessWidget {
  final List<OutboxItem> items;
  const _NotSentBox({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.accent3.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.accent3.withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Not sent. The server refused these:',
            style: TextStyle(color: AppColors.accent3, fontSize: 12.5, fontWeight: FontWeight.w700)),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    [item.label.isEmpty ? item.path : item.label, if (item.body['content'] is String) '"${item.body['content']}"']
                        .join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  Text('${item.failedReason}${item.failedAt == null ? '' : ', ${savedAgo(item.failedAt!)}'}',
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
                ]),
              ),
              TextButton(onPressed: () => Outbox.instance.retry(item), child: const Text('Retry')),
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Delete this item?'),
                      content: const Text('It will not be sent. This cannot be undone.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
                      ],
                    ),
                  );
                  if (ok == true) await Outbox.instance.discard(item);
                },
                child: const Text('Delete'),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// Offline: sync now, last sync, saved data size, queued items.
class _OfflineCard extends StatefulWidget {
  const _OfflineCard();
  @override
  State<_OfflineCard> createState() => _OfflineCardState();
}

class _OfflineCardState extends State<_OfflineCard> {
  (int, int) _stats = (0, 0);

  @override
  void initState() {
    super.initState();
    OfflineSync.instance.loadLastSync();
    _refreshStats();
    OfflineSync.instance.addListener(_onSync);
  }

  @override
  void dispose() {
    OfflineSync.instance.removeListener(_onSync);
    super.dispose();
  }

  bool _wasRunning = false;
  void _onSync() {
    final running = OfflineSync.instance.running;
    if (_wasRunning && !running) _refreshStats();
    _wasRunning = running;
  }

  Future<void> _refreshStats() async {
    final s = await OfflineStore.instance.stats();
    if (mounted) setState(() => _stats = s);
  }

  static String _size(int b) => b < 1024 * 1024 ? '${(b / 1024).toStringAsFixed(0)} KB' : '${(b / 1048576).toStringAsFixed(1)} MB';

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Clear saved data?'),
        content: const Text('Offline copies on this phone will be removed. They are downloaded again when you use the app online.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok != true) return;
    await OfflineStore.instance.clear();
    await OfflineSync.instance.forget();
    _refreshStats();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([OfflineSync.instance, Outbox.instance, NetworkStatus.instance]),
      builder: (context, _) {
        final sync = OfflineSync.instance;
        final online = NetworkStatus.instance.online;
        final pending = Outbox.instance.waiting.length;
        final failed = Outbox.instance.failedItems;
        final last = sync.lastSync;
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          color: AppColors.bgCard,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, color: AppColors.accent, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Offline use', style: TextStyle(color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
              ),
              Text(online ? 'Online' : 'Offline',
                  style: TextStyle(color: online ? AppColors.accent2 : AppColors.accent3, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 8),
            Text(
              'Your modules, their newest records, reports and chats are saved on this phone and open without internet. '
              'Messages, pings and site photos made offline are sent when you are back online.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 10),
            Text(
              [
                last == null ? 'Not synced yet' : 'Last synced ${savedAgo(last)}',
                _stats.$1 == 0 ? 'nothing saved' : '${_size(_stats.$2)} on this phone',
                if (pending > 0) '$pending waiting to send',
                if (failed.isNotEmpty) '${failed.length} not sent',
              ].join(', '),
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            if (sync.running) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: sync.progress, minHeight: 4, borderRadius: BorderRadius.circular(4)),
              const SizedBox(height: 4),
              Text('Saving ${sync.step}…', style: TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
            ] else if (sync.lastError != null) ...[
              const SizedBox(height: 6),
              Text(sync.lastError!, style: TextStyle(color: AppColors.accent3, fontSize: 12)),
            ],
            if (failed.isNotEmpty) ...[
              const SizedBox(height: 10),
              _NotSentBox(items: failed),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: sync.running || !online ? null : () => sync.run(),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.onAccent),
                  icon: const Icon(Icons.download_for_offline_outlined, size: 19),
                  label: Text(sync.running ? 'Syncing…' : 'Sync for offline'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: sync.running ? null : _clear,
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.accent, side: BorderSide(color: AppColors.glassBorder)),
                child: const Text('Clear'),
              ),
            ]),
          ]),
        );
      },
    );
  }
}
