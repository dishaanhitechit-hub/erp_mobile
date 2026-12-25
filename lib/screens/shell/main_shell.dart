import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/access_control.dart';
import '../../services/api_service.dart';
import '../../services/calm.dart';
import '../../theme/app_theme.dart';
import '../common/module_router.dart';
import '../common/notification_links.dart';
import '../home/home_screen.dart';
import '../modules/modules_screen.dart';
import '../profile/profile_screen.dart';
import '../project/project_picker.dart';
import '../search/search_screen.dart';
import '../comm/comm_screen.dart';
import '../issues/issues_screen.dart';
import '../native/ops_screens.dart' show refreshApprovalAccess;
import '../../services/comm_api.dart';
import '../../services/comm_notifier.dart';
import '../../services/offline_store.dart';
import '../../services/pins.dart';
import '../../services/dpr_queue.dart';
import '../../services/offline_sync.dart';
import '../../services/task_actions.dart';

/// Bottom-nav shell (4 tabs and the project switch).
class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _tab = 0;
  final _opened = <int>{0};

  @override
  void initState() {
    super.initState();
    // First launch after login: ask for the working project.
    Calm.watch();
    RecentModules.instance.load();
    Pins.loadAll();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (ApiService.instance.projectCode == null && mounted) await showProjectPicker(context);
      // after the project, so Android's notification question does not cover the picker
      if (mounted) CommNotifier.instance.start();
      _ready = true;
      _openTapped(); // the app was opened by tapping a notification
    });
    // Unread badges + phone notifications for pings/messages from web or other phones
    CommNotifier.instance.commTab.addListener(_openComm);
    CommNotifier.instance.tapped.addListener(_openTapped);
    // Offline: send anything queued and refresh the saved copy in the background.
    WidgetsBinding.instance.addObserver(this);
    Outbox.instance.flush();
    Future.delayed(const Duration(seconds: 8), OfflineSync.instance.autoSync);
    if (AccessControl.tasksOnMobile) RunningTask.instance.refresh(); // sticky timer bar if a task clock is running
    refreshIssueAccess(); // show "Issues & Requests" only to its members
    refreshApprovalAccess(); // and Approvals only to approvers
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      CommNotifier.instance.sendHeartbeat(); // back to "online, app open"
      CommNotifier.instance.setForeground(true);
      setState(() {}); // today's date on Home
      Outbox.instance.flush();
      DprQueue.instance.flush();
      OfflineSync.instance.autoSync();
      if (AccessControl.tasksOnMobile) RunningTask.instance.refresh();
    } else if (state == AppLifecycleState.paused) {
      CommNotifier.instance.sendHeartbeat(); // "online, in background"
      CommNotifier.instance.setForeground(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    CommNotifier.instance.commTab.removeListener(_openComm);
    CommNotifier.instance.tapped.removeListener(_openTapped);
    super.dispose();
  }

  bool _ready = false;

  void _openComm() {
    if (!mounted || CommNotifier.instance.commTab.value == null) return;
    Navigator.popUntil(context, (r) => r.isFirst);
    setState(() => _tab = 2);
  }

  void _openTapped() {
    final t = CommNotifier.instance.tapped.value;
    if (t == null || !_ready || !mounted) return;
    CommNotifier.instance.tapped.value = null;
    final id = t['alertId'];
    if (id is int) CommApi.markNotificationRead(id).then((_) => CommNotifier.instance.check()).catchError((_) {});
    final target = NotifTarget.of('${t['type'] ?? ''}', t['data'] is Map ? t['data'] as Map : const {});
    if (target is NoTarget) return CommNotifier.instance.showTab(CommTab.alerts);
    target.open(context);
  }

  void _switchProject() {
    HapticFeedback.lightImpact();
    showProjectPicker(context);
  }

  void _openSearch() => Navigator.push(
        context,
        SearchScreen.route(),
      );

  @override
  Widget build(BuildContext context) {
    _opened.add(_tab);
    final pages = [
      HomeScreen(onSearch: _openSearch),
      const ModulesScreen(),
      const CommScreen(),
      const ProfileScreen(),
    ];
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        // a tab is built the first time it is opened, then kept
        body: _TabRise(
          index: _tab,
          child: IndexedStack(index: _tab, children: [
            for (var i = 0; i < pages.length; i++) _opened.contains(i) ? HeroMode(enabled: i == _tab, child: TickerMode(enabled: i == _tab, child: pages[i])) : const SizedBox(),
          ]),
        ),
        // not while typing: it would ride up on the keyboard
        floatingActionButton: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : _ProjectButton(onTap: _switchProject),
        floatingActionButtonLocation: const _RaisedCentre(),
        floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(color: AppColors.bgCard, border: Border(top: BorderSide(color: AppColors.divider))),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 60,
              child: Row(children: [
                _item(0, Icons.home_outlined, Icons.home, 'Home'),
                _item(1, Icons.grid_view_outlined, Icons.grid_view_outlined, 'Modules'),
                // the raised button stands here; this is its name
                Expanded(
                  child: ExcludeSemantics(
                    child: InkWell(
                      onTap: _switchProject,
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Text('Project', textScaler: _barText(context), maxLines: 1, style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.2)),
                        const SizedBox(height: 9),
                      ]),
                    ),
                  ),
                ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: CommNotifier.instance,
                    builder: (_, __) => _itemBody(2, Icons.forum_outlined, Icons.forum, 'Chats', badge: CommNotifier.instance.total),
                  ),
                ),
                _item(3, Icons.person_outline, Icons.person, 'Profile'),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// The bar has one height, so its names grow only a little with large text.
  static TextScaler _barText(BuildContext context) => MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.1);

  Widget _item(int i, IconData icon, IconData on, String label) => Expanded(child: _itemBody(i, icon, on, label));

  Widget _itemBody(int i, IconData icon, IconData on, String label, {int badge = 0}) {
    final sel = _tab == i;
    return Semantics(
      selected: sel,
      child: InkWell(
        onTap: () {
          if (!sel) HapticFeedback.selectionClick();
          setState(() => _tab = i);
          // Pick up a profile photo added/changed elsewhere (e.g. on the web).
          if (i == 0 || i == 3) ApiService.instance.refreshMe();
          if (i == 2) CommNotifier.instance.check();
        },
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Badge(
            isLabelVisible: badge > 0,
            label: Text(badge > 99 ? '99+' : '$badge'),
            child: Icon(sel ? on : icon, color: sel ? AppColors.accent : AppColors.textMuted, size: 24),
          ),
          const SizedBox(height: 3),
          Text(label, textScaler: _barText(context), maxLines: 1, style: TextStyle(color: sel ? AppColors.accent : AppColors.textSecondary, fontSize: 11.5, height: 1.2, fontWeight: sel ? FontWeight.w600 : FontWeight.w400)),
        ]),
      ),
    );
  }
}

/// The page of a newly chosen tab settles up into place. Only moves what is
/// already painted, so it is smooth on slow phones too.
class _TabRise extends StatefulWidget {
  final int index;
  final Widget child;
  const _TabRise({required this.index, required this.child});
  @override
  State<_TabRise> createState() => _TabRiseState();
}

class _TabRiseState extends State<_TabRise> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 220), value: 1);
  late final _at = Tween(begin: const Offset(0, 0.018), end: Offset.zero).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));

  @override
  void didUpdateWidget(_TabRise old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SlideTransition(position: _at, child: widget.child);
}

/// Round button standing out of the middle of the bottom bar, like the scan
/// button of a payment app: switching project is what this app is steered by.
class _ProjectButton extends StatefulWidget {
  final VoidCallback onTap;
  const _ProjectButton({required this.onTap});
  @override
  State<_ProjectButton> createState() => _ProjectButtonState();
}

class _ProjectButtonState extends State<_ProjectButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Switch project',
        child: GestureDetector(
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: AnimatedScale(
            scale: _down ? 0.92 : 1,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            child: Container(
              width: 62,
              height: 62,
              // the ring in the bar's own colour lifts it off the page without a shadow
              decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.bgCard),
              padding: const EdgeInsets.all(5),
              child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.accent),
                child: Icon(Icons.apartment, color: AppColors.onAccent, size: 27),
              ),
            ),
          ),
        ),
      );
}

/// Centred, two fifths above the bar.
class _RaisedCentre extends FloatingActionButtonLocation {
  const _RaisedCentre();
  @override
  Offset getOffset(ScaffoldPrelayoutGeometry g) => Offset(
      (g.scaffoldSize.width - g.floatingActionButtonSize.width) / 2, g.contentBottom - g.floatingActionButtonSize.height * 0.4);
}
