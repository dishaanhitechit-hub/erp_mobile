import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../config/api.dart';
import '../../widgets/pp_widgets.dart';

/// The company's privacy policy (one page for Edox and Edox Flow), as Google
/// Play asks for inside the app. Open to people who are not signed in too.
class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({super.key});

  static void open(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()));

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  static final _page = Uri.parse(ApiConfig.privacyPolicy);
  late final WebViewController _web;
  int _progress = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) { if (mounted) setState(() => _progress = p); },
        onWebResourceError: (e) { if (mounted && (e.isForMainFrame ?? true)) setState(() => _failed = true); },
        // a page to read, not a browser: only the policy itself
        onNavigationRequest: (r) {
          final to = Uri.tryParse(r.url);
          final same = to != null && to.host.replaceFirst('www.', '') == _page.host && to.path.startsWith(_page.path);
          return !r.isMainFrame || same ? NavigationDecision.navigate : NavigationDecision.prevent;
        },
      ))
      ..loadRequest(_page);
  }

  void _again() {
    setState(() { _failed = false; _progress = 0; });
    _web.loadRequest(_page);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PPAppBar(title: 'Privacy policy', subtitle: 'dishaanhitech.com/privacy-policy'),
        body: _failed
            ? LoadFailed(what: 'the privacy policy', message: 'Check your internet and try again.', onRetry: _again)
            : Stack(children: [
                WebViewWidget(controller: _web),
                if (_progress < 100) LinearProgressIndicator(value: _progress / 100, minHeight: 2),
              ]),
      );
}
