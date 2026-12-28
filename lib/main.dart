import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme/app_theme.dart';
import 'services/api_service.dart';
import 'services/call_service.dart';
import 'services/dpr_queue.dart';
import 'services/motion.dart';
import 'services/offline_store.dart';
import 'screens/auth/login_screen.dart';
import 'screens/consent/consent_screen.dart';
import 'screens/mis/running_task_bar.dart';
import 'screens/shell/main_shell.dart';
import 'widgets/edox.dart';
import 'widgets/offline_banner.dart';
import 'config/access_control.dart';
import 'config/api.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Small phones: keep decoded pictures from filling the memory.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 40 << 20;
  await Future.wait([ThemeController.instance.load(), Motion.load()]); // also sets the status-bar style
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ErpApp());
  Motion.watch();
}

/// First screen: the mark builds up while the saved login is read. Never waits
/// long for the network — on a bad connection the app opens with saved data.
class BootScreen extends StatefulWidget {
  const BootScreen({super.key});
  @override
  State<BootScreen> createState() => _BootScreenState();
}

class _BootScreenState extends State<BootScreen> {
  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final shown = Future<void>.delayed(EdoxLogo.introTime);
    var route = '/login';
    try {
      final loggedIn = await ApiService.instance.isLoggedIn();
      await Outbox.instance.load();
      NetworkStatus.instance.start();
      DprQueue.instance.start(); // site photos taken offline upload when back online
      if (loggedIn) {
        final consent = await _checkConsent().timeout(const Duration(seconds: 4), onTimeout: () => false);
        route = consent ? '/consent' : '/home';
      }
    } catch (_) {} // unreadable saved login: sign in again
    await shown;
    if (!mounted) return;
    final Widget page = switch (route) { '/home' => const MainShell(), '/consent' => const ConsentScreen(), _ => const LoginScreen() };
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      settings: RouteSettings(name: route),
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
    ));
  }

  @override
  Widget build(BuildContext context) {
    // like Android's splash: by the phone's own dark mode, not the app's theme
    final sheet = BrandSheet.of(MediaQuery.platformBrightnessOf(context));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.sheetOverlay(MediaQuery.platformBrightnessOf(context)),
      child: Scaffold(
        backgroundColor: sheet.bg,
        body: Center(child: Hero(tag: 'edox-logo', child: EdoxLogo(width: 244, ink: sheet.ink, intro: true))),
      ),
    );
  }
}

/// Returns true when the backend says the user must accept the current agreement.
/// Falls back to false (allow access) when offline so the app remains usable.
Future<bool> _checkConsent() async {
  try {
    final data = await ApiService.instance.get(
      ApiConfig.consentStatus,
      projectScoped: false,
    );
    final first = data is List && data.isNotEmpty ? data.first : data;
    if (first is Map) return first['consent_required'] == true;
    return false;
  } catch (_) {
    return false;
  }
}

class ErpApp extends StatelessWidget {
  const ErpApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: ThemeController.instance,
      builder: (context, palette, _) => MaterialApp(
        title: 'Edox',
        navigatorKey: appNavigatorKey,
        theme: AppTheme.theme,
        scrollBehavior: const AppScroll(),
        debugShowCheckedModeBanner: false,
        home: const BootScreen(),
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.overlay,
          child: ValueListenableBuilder(
            valueListenable: Motion.less,
            // every animation of the app asks MediaQuery, so this one place is enough
            builder: (context, less, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: less || MediaQuery.disableAnimationsOf(context)),
              child: child!,
            ),
            child: OfflineBanner(child: AccessControl.tasksOnMobile ? RunningTaskBar(child: child ?? const SizedBox()) : child ?? const SizedBox()),
          ),
        ),
        routes: {
          '/login':   (_) => const LoginScreen(),
          '/consent': (_) => const ConsentScreen(),
          '/home':    (_) => const MainShell(),
        },
      ),
    );
  }
}
