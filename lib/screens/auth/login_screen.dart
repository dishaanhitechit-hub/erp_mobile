import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../common/privacy_policy_screen.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/bridge_art.dart';
import '../../widgets/edox.dart';
import '../../widgets/pp_widgets.dart';
import '../consent/consent_screen.dart';
import '../home/home_screen.dart' show firstName;
import '../shell/main_shell.dart';

/// Sign in. The page is one drawing sheet with an unfinished bridge: the left
/// half is built when the username is filled in, the right half with the
/// password. While the server checks, a light runs along the deck; when it
/// says yes the span closes and the bridge moves to its place on Home.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with TickerProviderStateMixin {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _passFocus = FocusNode();
  bool _loading = false;
  bool _obscure = true;
  String? _error;
  String? _known; // first name of whoever signed in here last

  static const _start = 0.34; // the deck before anything is typed
  late final _left = _ctl(360), _right = _ctl(360), _join = _ctl(300), _light = _ctl(1500);
  AnimationController _ctl(int ms) => AnimationController(vsync: this, duration: Duration(milliseconds: ms));

  @override
  void initState() {
    super.initState();
    _user.addListener(() => _build(_left, _user));
    _pass.addListener(() => _build(_right, _pass));
    _remember();
  }

  static const _userKey = 'last_login', _nameKey = 'last_login_name';

  Future<void> _remember() async {
    try {
      final p = await SharedPreferences.getInstance();
      final u = p.getString(_userKey);
      if (u == null || !mounted || _user.text.isNotEmpty) return;
      _user.text = u;
      setState(() => _known = p.getString(_nameKey));
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in [_left, _right, _join, _light]) { c.dispose(); }
    _user.dispose();
    _pass.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.disableAnimationsOf(context);

  void _build(AnimationController half, TextEditingController text) {
    final to = text.text.trim().isEmpty ? 0.0 : 1.0;
    if (half.value == to || !mounted) return;
    _still ? half.value = to : half.animateTo(to, curve: Curves.easeInOutCubic);
  }

  Future<void> _login() async {
    if (_loading) return;
    if (_user.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'Enter your username and password.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    if (!_still) _light.repeat();
    try {
      final data = await ApiService.instance.login(_user.text.trim(), _pass.text);
      if (!mounted) return;
      if (data['token'] != null || data['access_token'] != null) {
        TextInput.finishAutofillContext();
        final consentRequired = data['user']?['consent_required'] == true;
        await _welcome();
        if (!mounted) return;
        Navigator.pushReplacement(context, PageRouteBuilder(
          settings: RouteSettings(name: consentRequired ? '/consent' : '/home'),
          transitionDuration: Duration(milliseconds: _still ? 0 : 480),
          pageBuilder: (_, __, ___) => consentRequired ? const ConsentScreen() : const MainShell(),
          transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeInOut), child: child),
        ));
        return;
      }
      setState(() => _error = data['message'] ?? data['msg'] ?? 'Wrong username or password.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not reach the server. Check your internet and try again.');
    }
    if (mounted) {
      _light..stop()..value = 0;
      HapticFeedback.mediumImpact();
      setState(() => _loading = false);
    }
  }

  /// The span closes.
  Future<void> _welcome() async {
    BridgeArt.finished();
    HapticFeedback.lightImpact();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_userKey, _user.text.trim()); // never the password
      await p.setString(_nameKey, firstName(ApiService.instance.userName));
    } catch (_) {}
    if (!mounted) return;
    _light..stop()..value = 0;
    _still ? _join.value = 1 : await _join.forward();
  }

  static String get _greeting {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final brightness = AppColors.palette.brightness, sheet = BrandSheet.of(brightness);
    final size = MediaQuery.sizeOf(context), typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    signInInk = sheet.teal;
    final bridge = (size.height * 0.2).clamp(96.0, 180.0);
    OutlineInputBorder edge(Color c, double w) => OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.sheetOverlay(brightness),
      child: Theme(
        // the sheet has the brand's teal, whatever preset the app uses inside
        data: AppTheme.theme.copyWith(
          colorScheme: AppTheme.theme.colorScheme.copyWith(primary: sheet.teal),
          textSelectionTheme: TextSelectionThemeData(cursorColor: sheet.teal, selectionColor: sheet.teal.withValues(alpha: 0.25), selectionHandleColor: sheet.teal),
          inputDecorationTheme: AppTheme.theme.inputDecorationTheme.copyWith(
            fillColor: AppColors.bgCard,
            focusedBorder: edge(sheet.teal, 1.6),
            floatingLabelStyle: TextStyle(color: sheet.teal),
          ),
        ),
        child: Scaffold(
          backgroundColor: sheet.bg,
          body: Stack(children: [
            Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: BlueprintPainter(sheet.line)))),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight - 16),
                    child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Column(children: [
                        // makes room while the keyboard is up
                        AnimatedContainer(duration: Duration(milliseconds: _still ? 0 : 200), curve: Curves.easeOut, height: typing ? 14 : size.height * 0.065),
                        Hero(tag: 'edox-logo', child: EdoxLogo(width: 196, ink: sheet.ink)),
                        const SizedBox(height: 11),
                        EdoxTagline(color: sheet.teal, size: 10),
                        AnimatedContainer(
                          duration: Duration(milliseconds: _still ? 0 : 200),
                          curve: Curves.easeOut,
                          height: typing ? bridge * 0.55 : bridge,
                          margin: EdgeInsets.only(top: typing ? 6 : 26),
                          child: Hero(
                            tag: 'bridge',
                            flightShuttleBuilder: bridgeFlight,
                            child: RepaintBoundary(
                              child: AnimatedBuilder(
                                animation: Listenable.merge([_left, _right, _join, _light]),
                                builder: (_, __) => CustomPaint(
                                  size: Size.infinite,
                                  painter: BridgePainter(
                                    left: _start + (1 - _start) * _left.value,
                                    right: _start + (1 - _start) * _right.value,
                                    join: _join.value,
                                    // there and back
                                    light: _light.isAnimating ? 0.06 + 0.88 * Curves.easeInOut.transform(1 - (2 * _light.value - 1).abs()) : null,
                                    color: sheet.teal,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ]),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 26, 24, 0),
                        child: AutofillGroup(child: _form(sheet)),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 26),
                        child: Text('Dishaan Hi-tech (India) Pvt. Ltd.', textAlign: TextAlign.center, style: AppText.meta),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _form(BrandSheet sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_known == null ? _greeting : 'Welcome back, $_known', style: AppText.hero.copyWith(fontSize: 24)),
        const SizedBox(height: 3),
        Text('Sign in to your sites, materials, bills and people.', style: AppText.sub.copyWith(fontSize: 14)),
        const SizedBox(height: 20),
        TextField(
          controller: _user,
          autofillHints: const [AutofillHints.username],
          textInputAction: TextInputAction.next,
          autocorrect: false,
          enabled: !_loading,
          onChanged: (_) { if (_known != null) setState(() => _known = null); },
          onSubmitted: (_) => _passFocus.requestFocus(),
          decoration: const InputDecoration(labelText: 'Username or mobile number', prefixIcon: Icon(Icons.person_outline, size: 21)),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _pass,
          focusNode: _passFocus,
          autofillHints: const [AutofillHints.password],
          obscureText: _obscure,
          textInputAction: TextInputAction.done,
          enabled: !_loading,
          onSubmitted: (_) => _login(),
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: const Icon(Icons.lock_outline, size: 21),
            suffixIcon: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: AppColors.textMuted, size: 21),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        AnimatedSize(
          duration: Duration(milliseconds: _still ? 0 : 160),
          alignment: Alignment.topCenter,
          child: _error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.error, color: AppColors.danger, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!, style: AppText.sub.copyWith(color: AppColors.danger))),
                  ]),
                ),
        ),
        const SizedBox(height: 20),
        _SignInButton(busy: _loading, sheet: sheet, light: _light, onTap: _login),
        const SizedBox(height: 14),
        Text('Forgot your password? Reset it on the web.', textAlign: TextAlign.center, style: AppText.meta.copyWith(fontSize: 12.5)),
        Center(child: TextButton(onPressed: () => PrivacyPolicyScreen.open(context), child: const Text('Privacy policy', style: TextStyle(fontSize: 12.5)))),
      ]);
}

/// One solid colour, the same corners as the fields above it. While the server
/// checks, a line of light runs along its foot, in step with the one on the
/// bridge.
class _SignInButton extends StatelessWidget {
  final bool busy;
  final BrandSheet sheet;
  final AnimationController light;
  final VoidCallback onTap;
  const _SignInButton({required this.busy, required this.sheet, required this.light, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = sheet == BrandSheet.dark ? const Color(0xFF07181A) : Colors.white;
    return Material(
      color: sheet.teal,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy ? null : onTap,
        splashColor: ink.withValues(alpha: 0.12),
        highlightColor: ink.withValues(alpha: 0.08),
        child: SizedBox(
          height: 52,
          child: Stack(alignment: Alignment.center, children: [
            Text(busy ? 'Signing in' : 'Sign in', style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w600)),
            if (busy && !MediaQuery.disableAnimationsOf(context))
              Positioned(left: 0, right: 0, bottom: 0, height: 3, child: RepaintBoundary(child: CustomPaint(painter: _FootLight(light, ink)))),
          ]),
        ),
      ),
    );
  }
}

class _FootLight extends CustomPainter {
  final Animation<double> t;
  final Color ink;
  _FootLight(this.t, this.ink) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final long = size.width * 0.3, x = -long + (size.width + long) * Curves.easeInOut.transform(1 - (2 * t.value - 1).abs());
    canvas.drawRect(Rect.fromLTWH(x, 0, long, size.height), Paint()..color = ink.withValues(alpha: 0.75));
  }

  @override
  bool shouldRepaint(_FootLight old) => old.ink != ink;
}
