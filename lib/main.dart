import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme/app_theme.dart';
import 'services/api_service.dart';
import 'services/call_service.dart';
import 'services/dpr_queue.dart';
import 'services/offline_store.dart';
import 'screens/auth/login_screen.dart';
import 'screens/consent/consent_screen.dart';
import 'screens/mis/running_task_bar.dart';
import 'screens/shell/main_shell.dart';
import 'widgets/offline_banner.dart';
import 'config/api.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await ThemeController.instance.load(); // also sets the status-bar style
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final loggedIn = await ApiService.instance.isLoggedIn();
  await Outbox.instance.load();
  NetworkStatus.instance.start();
  DprQueue.instance.start(); // site photos taken offline upload when back online

  String initialRoute = '/login';
  if (loggedIn) {
    final consentRequired = await _checkConsent();
    initialRoute = consentRequired ? '/consent' : '/home';
  }

  runApp(ErpApp(initialRoute: initialRoute));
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
  final String initialRoute;
  const ErpApp({super.key, required this.initialRoute});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: ThemeController.instance,
      builder: (context, palette, _) => MaterialApp(
        title: 'PRAX ERP',
        navigatorKey: appNavigatorKey,
        theme: AppTheme.theme,
        debugShowCheckedModeBanner: false,
        initialRoute: initialRoute,
        builder: (context, child) => OfflineBanner(child: RunningTaskBar(child: child ?? const SizedBox())),
        routes: {
          '/login':   (_) => const LoginScreen(),
          '/consent': (_) => const ConsentScreen(),
          '/home':    (_) => const MainShell(),
        },
      ),
    );
  }
}
