import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Edox design system.
///
///  • Steel "blueprint" blue by default, the same family as the web ERP. The
///    other presets change colours, icons and drawings, never the layout.
///  • Flat, full-width white sections on a grey band — no floating boxes,
///    no shadows, no gradients. This is also what keeps scrolling smooth on
///    low-end phones (nothing to blur or blend).
///  • The phone's own font. Nothing is downloaded, numbers use fixed-width
///    digits so amounts line up.
/// The site drawing on Home.
enum ArtStyle { bridge, viaduct, dam, hills, arch, tower, skyline }

/// Texture of the header.
enum Motif { grid, bricks, waves, contours, dots, hatch, none }

/// Family of the module icons.
enum IconStyle { outlined, rounded, sharp, filled }

class AppPalette {
  final String id, name;
  final Brightness brightness;

  /// Screen band, section surface, header bar.
  final Color bg, bgCard, header;

  /// Brand colour for actions, links and selected items.
  final Color accent, accentDark, accentLight;

  /// Meaning colours: 2 = good, 3 = problem, 4 = needs attention.
  final Color accent2, accent3, accent4;
  final Color inputFill, line, textPrimary, textSecondary, textMuted;

  /// What gives a preset its character besides colour.
  final ArtStyle art;
  final Motif motif;
  final IconStyle icons;

  /// People avatars and chart series only.
  final List<Color> moduleColors;

  const AppPalette({
    required this.id,
    required this.name,
    this.brightness = Brightness.light,
    this.art = ArtStyle.bridge,
    this.motif = Motif.grid,
    this.icons = IconStyle.outlined,
    required this.bg,
    required this.bgCard,
    required this.header,
    required this.accent,
    required this.accentDark,
    required this.accentLight,
    required this.accent2,
    required this.accent3,
    required this.accent4,
    required this.inputFill,
    required this.line,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.moduleColors,
  });

  bool get isDark => brightness == Brightness.dark;
}

class AppThemes {
  static const light = AppPalette(
    id: 'light', name: 'Steel Blue',
    bg: Color(0xFFEDF1F5), bgCard: Color(0xFFFFFFFF), header: Color(0xFF123A6B),
    accent: Color(0xFF1B5AA6), accentDark: Color(0xFF123A6B), accentLight: Color(0xFF5B8FCB),
    accent2: Color(0xFF1A7A45), accent3: Color(0xFFC02B2B), accent4: Color(0xFF9A5B00),
    inputFill: Color(0xFFF2F5F8), line: Color(0xFFE2E8EE),
    textPrimary: Color(0xFF14202E), textSecondary: Color(0xFF4C5A69), textMuted: Color(0xFF5F6C7A),
    moduleColors: [Color(0xFF1B5AA6), Color(0xFF1A7A6C), Color(0xFF8A4B2A), Color(0xFF6A4A9C), Color(0xFF9A5B00), Color(0xFF2F6B8F), Color(0xFF9C3A5B), Color(0xFF3F6B2E)],
  );

  static const classic = AppPalette(
    id: 'classic', name: 'Classic Brown', art: ArtStyle.viaduct, motif: Motif.bricks, icons: IconStyle.sharp,
    bg: Color(0xFFF5EEE4), bgCard: Color(0xFFFFFDFA), header: Color(0xFF4E2C17),
    accent: Color(0xFF7B4A2A), accentDark: Color(0xFF4E2C17), accentLight: Color(0xFFB07A4F),
    accent2: Color(0xFF4F6B22), accent3: Color(0xFFB3301F), accent4: Color(0xFF8F5A00),
    inputFill: Color(0xFFF6EFE5), line: Color(0xFFEADFD0),
    textPrimary: Color(0xFF3B2416), textSecondary: Color(0xFF6B4E39), textMuted: Color(0xFF7A624F),
    moduleColors: [Color(0xFF7B4A2A), Color(0xFF1B5AA6), Color(0xFF1A7A6C), Color(0xFF8A4B2A), Color(0xFF6A4A9C), Color(0xFF9A5B00), Color(0xFF2F6B8F), Color(0xFF9C3A5B)],
  );

  static const ocean = AppPalette(
    id: 'ocean', name: 'Ocean Teal', art: ArtStyle.dam, motif: Motif.waves, icons: IconStyle.rounded,
    bg: Color(0xFFE9F2F3), bgCard: Color(0xFFFFFFFF), header: Color(0xFF0B4650),
    accent: Color(0xFF0B6B7A), accentDark: Color(0xFF0B4650), accentLight: Color(0xFF4C9DAA),
    accent2: Color(0xFF2B7A3B), accent3: Color(0xFFBF3030), accent4: Color(0xFF925600),
    inputFill: Color(0xFFF0F6F7), line: Color(0xFFDCE8EA),
    textPrimary: Color(0xFF10272C), textSecondary: Color(0xFF435A60), textMuted: Color(0xFF5A6E74),
    moduleColors: [Color(0xFF0B6B7A), Color(0xFF1B5AA6), Color(0xFF1A7A6C), Color(0xFF8A4B2A), Color(0xFF6A4A9C), Color(0xFF9A5B00), Color(0xFF2F6B8F), Color(0xFF9C3A5B)],
  );

  static const forest = AppPalette(
    id: 'forest', name: 'Forest Green', art: ArtStyle.hills, motif: Motif.contours, icons: IconStyle.rounded,
    bg: Color(0xFFEDF3EB), bgCard: Color(0xFFFFFFFF), header: Color(0xFF1B4227),
    accent: Color(0xFF2E6B3F), accentDark: Color(0xFF1B4227), accentLight: Color(0xFF5E9C6C),
    accent2: Color(0xFF2E6B3F), accent3: Color(0xFFB23A26), accent4: Color(0xFF8A5A00),
    inputFill: Color(0xFFF2F7F0), line: Color(0xFFDFE8DB),
    textPrimary: Color(0xFF1A2B1F), textSecondary: Color(0xFF475B4C), textMuted: Color(0xFF5C6E60),
    moduleColors: [Color(0xFF2E6B3F), Color(0xFF1B5AA6), Color(0xFF1A7A6C), Color(0xFF8A4B2A), Color(0xFF6A4A9C), Color(0xFF9A5B00), Color(0xFF2F6B8F), Color(0xFF9C3A5B)],
  );

  static const plum = AppPalette(
    id: 'plum', name: 'Plum', art: ArtStyle.arch, motif: Motif.dots, icons: IconStyle.filled,
    bg: Color(0xFFF2EEF5), bgCard: Color(0xFFFFFFFF), header: Color(0xFF3C2350),
    accent: Color(0xFF6C3D8E), accentDark: Color(0xFF3C2350), accentLight: Color(0xFF9A72B8),
    accent2: Color(0xFF1F7A48), accent3: Color(0xFFBD2B45), accent4: Color(0xFF955600),
    inputFill: Color(0xFFF6F2F9), line: Color(0xFFE7DFEC),
    textPrimary: Color(0xFF26192F), textSecondary: Color(0xFF584A62), textMuted: Color(0xFF6C5F76),
    moduleColors: [Color(0xFF6C3D8E), Color(0xFF1B5AA6), Color(0xFF1A7A6C), Color(0xFF8A4B2A), Color(0xFF6A4A9C), Color(0xFF9A5B00), Color(0xFF2F6B8F), Color(0xFF9C3A5B)],
  );

  static const graphite = AppPalette(
    id: 'graphite', name: 'Graphite', art: ArtStyle.tower, motif: Motif.hatch, icons: IconStyle.sharp,
    bg: Color(0xFFEEEFF1), bgCard: Color(0xFFFFFFFF), header: Color(0xFF22262C),
    accent: Color(0xFF38414D), accentDark: Color(0xFF22262C), accentLight: Color(0xFF78838F),
    accent2: Color(0xFF1F7A48), accent3: Color(0xFFBE2D2D), accent4: Color(0xFF925600),
    inputFill: Color(0xFFF4F5F6), line: Color(0xFFE2E4E7),
    textPrimary: Color(0xFF171A1E), textSecondary: Color(0xFF4A5058), textMuted: Color(0xFF626973),
    moduleColors: [Color(0xFF38414D), Color(0xFF1B5AA6), Color(0xFF1A7A6C), Color(0xFF8A4B2A), Color(0xFF6A4A9C), Color(0xFF9A5B00), Color(0xFF2F6B8F), Color(0xFF9C3A5B)],
  );

  static const dark = AppPalette(
    id: 'dark', name: 'Night Blue', brightness: Brightness.dark,
    bg: Color(0xFF0B1118), bgCard: Color(0xFF141C26), header: Color(0xFF17283D),
    accent: Color(0xFF7DB0EE), accentDark: Color(0xFF17283D), accentLight: Color(0xFFA9CCF5),
    accent2: Color(0xFF5FC48A), accent3: Color(0xFFF0837C), accent4: Color(0xFFE5AC55),
    inputFill: Color(0xFF1D2733), line: Color(0xFF253140),
    textPrimary: Color(0xFFE9EEF4), textSecondary: Color(0xFFB2BECB), textMuted: Color(0xFF8C99A7),
    moduleColors: [Color(0xFF5B8FCB), Color(0xFF3F9C8C), Color(0xFFB57A56), Color(0xFF9278C4), Color(0xFFBF8A35), Color(0xFF5A96BA), Color(0xFFC06A89), Color(0xFF719F5D)],
  );

  static const midnight = AppPalette(
    id: 'midnight', name: 'Midnight Amber', art: ArtStyle.skyline, motif: Motif.dots, icons: IconStyle.filled, brightness: Brightness.dark,
    bg: Color(0xFF121318), bgCard: Color(0xFF1C1F26), header: Color(0xFF262A34),
    accent: Color(0xFFE0A15A), accentDark: Color(0xFF262A34), accentLight: Color(0xFFF2C38B),
    accent2: Color(0xFF8DBF6A), accent3: Color(0xFFF08472), accent4: Color(0xFFF0C04A),
    inputFill: Color(0xFF262A33), line: Color(0xFF2F343F),
    textPrimary: Color(0xFFF1EDE7), textSecondary: Color(0xFFBDB7AE), textMuted: Color(0xFF9A9890),
    moduleColors: [Color(0xFFBF8A35), Color(0xFF5B8FCB), Color(0xFF3F9C8C), Color(0xFFB57A56), Color(0xFF9278C4), Color(0xFF5A96BA), Color(0xFFC06A89), Color(0xFF719F5D)],
  );

  static const black = AppPalette(
    id: 'black', name: 'Pure Black', art: ArtStyle.tower, motif: Motif.none, icons: IconStyle.outlined, brightness: Brightness.dark,
    bg: Color(0xFF000000), bgCard: Color(0xFF0C0D0F), header: Color(0xFF16181C),
    accent: Color(0xFF8FC1B5), accentDark: Color(0xFF16181C), accentLight: Color(0xFFB9DDD4),
    accent2: Color(0xFF6CC48E), accent3: Color(0xFFF0837C), accent4: Color(0xFFE5AC55),
    inputFill: Color(0xFF191B1F), line: Color(0xFF24272C),
    textPrimary: Color(0xFFECEEF0), textSecondary: Color(0xFFB5BABF), textMuted: Color(0xFF8E959C),
    moduleColors: [Color(0xFF3F9C8C), Color(0xFF5B8FCB), Color(0xFFB57A56), Color(0xFF9278C4), Color(0xFFBF8A35), Color(0xFF5A96BA), Color(0xFFC06A89), Color(0xFF719F5D)],
  );

  static const lights = [light, classic, ocean, forest, plum, graphite];
  static const darks = [dark, midnight, black];
  static const all = [...lights, ...darks];

  static AppPalette byId(String? id) => all.firstWhere((p) => p.id == id, orElse: () => light);
}

class AppColors {
  static AppPalette palette = AppThemes.light;

  static Color get bg => palette.bg;
  static Color get bgCard => palette.bgCard;
  static Color get surface => palette.bgCard;
  static Color get header => palette.header;
  static Color get accent => palette.accent;
  static Color get accentDark => palette.accentDark;
  static Color get accentLight => palette.accentLight;
  static Color get accent2 => palette.accent2;
  static Color get accent3 => palette.accent3;
  static Color get accent4 => palette.accent4;

  static Color get success => palette.accent2;
  static Color get danger => palette.accent3;
  static Color get warning => palette.accent4;

  static Color get glassBorder => palette.line;
  static Color get divider => palette.line;
  static Color get inputFill => palette.inputFill;
  static Color get textPrimary => palette.textPrimary;
  static Color get textSecondary => palette.textSecondary;
  static Color get textMuted => palette.textMuted;
  static Color get skeleton => Color.lerp(palette.bgCard, palette.textMuted, palette.isDark ? 0.13 : 0.15)!;

  /// Text / icon colour on top of [accent] (buttons, chips).
  static Color get onAccent => palette.isDark ? const Color(0xFF10161D) : Colors.white;

  static List<Color> get moduleColors => palette.moduleColors;

  static const _light = [0xFF1B5AA6, 0xFF4C5A69, 0xFF8A4B2A, 0xFF1A7A6C, 0xFF6A4A9C, 0xFF9A5B00, 0xFF0B6B7A, 0xFF1A7A45, 0xFF9C3A5B, 0xFF2F55B0, 0xFFA33A2A];
  static const _dark = [0xFF7DB0EE, 0xFFA9B6C4, 0xFFD9A07B, 0xFF6CC7B7, 0xFFB9A1E6, 0xFFE0AE57, 0xFF6EC1CF, 0xFF7CCB95, 0xFFE394B0, 0xFF9DB4F2, 0xFFEE9A8B];

  /// Icon colour of the i-th section of the ERP.
  static Color sectionInk(int i) => Color((palette.isDark ? _dark : _light)[i % _light.length]);
}

/// The type scale. Six sizes, used everywhere.
class AppText {
  AppText._();
  static const _tab = [FontFeature.tabularFigures()];

  static TextStyle get hero => TextStyle(
      color: AppColors.textPrimary, fontSize: 28, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.4, fontFeatures: _tab);
  static TextStyle get heading => TextStyle(
      color: AppColors.textPrimary, fontSize: 17, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -0.1);
  static TextStyle get title => TextStyle(
      color: AppColors.textPrimary, fontSize: 15, height: 1.3, fontWeight: FontWeight.w600);
  static TextStyle get body => TextStyle(
      color: AppColors.textPrimary, fontSize: 14, height: 1.4, fontWeight: FontWeight.w400);
  static TextStyle get sub => TextStyle(
      color: AppColors.textSecondary, fontSize: 13, height: 1.35, fontWeight: FontWeight.w400);
  static TextStyle get meta => TextStyle(
      color: AppColors.textMuted, fontSize: 12, height: 1.35, fontWeight: FontWeight.w400, fontFeatures: _tab);
  static TextStyle get amount => TextStyle(
      color: AppColors.textPrimary, fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, fontFeatures: _tab);
}

/// Follow the phone's dark mode, or always light / always dark.
enum ThemeChoice { system, light, dark }

/// The user's preset for light and for dark, which of them is in use, and
/// repainting the app when that changes.
class ThemeController extends ValueNotifier<AppPalette> with WidgetsBindingObserver {
  ThemeController._() : super(AppThemes.light);
  static final instance = ThemeController._();
  static const _key = 'theme', _lightKey = 'theme_light', _darkKey = 'theme_dark', _choiceKey = 'theme_mode';

  ThemeChoice choice = ThemeChoice.light;
  AppPalette lightPreset = AppThemes.light, darkPreset = AppThemes.dark;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // older versions saved only one theme name
      final old = AppThemes.byId(prefs.getString(_key));
      final l = AppThemes.byId(prefs.getString(_lightKey)), d = AppThemes.byId(prefs.getString(_darkKey));
      lightPreset = prefs.containsKey(_lightKey) && !l.isDark ? l : old.isDark ? AppThemes.light : old;
      darkPreset = d.isDark ? d : old.isDark ? old : AppThemes.dark;
      choice = ThemeChoice.values.asNameMap()[prefs.getString(_choiceKey)] ?? (old.isDark ? ThemeChoice.dark : ThemeChoice.light);
    } catch (_) {}
    WidgetsBinding.instance.removeObserver(this);
    WidgetsBinding.instance.addObserver(this);
    _apply(_wanted);
  }

  AppPalette get _wanted => switch (choice) {
        ThemeChoice.light => lightPreset,
        ThemeChoice.dark => darkPreset,
        ThemeChoice.system =>
          WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark ? darkPreset : lightPreset,
      };

  @override
  void didChangePlatformBrightness() => _show();

  Future<void> setChoice(ThemeChoice c) {
    choice = c;
    return _changed();
  }

  /// Picks a preset. It shows at once, except when following the phone and
  /// the phone is in the other mode.
  Future<void> set(AppPalette p) {
    if (p.isDark) { darkPreset = p; } else { lightPreset = p; }
    if (choice != ThemeChoice.system) choice = p.isDark ? ThemeChoice.dark : ThemeChoice.light;
    return _changed();
  }

  Future<void> _changed() async {
    _show();
    notifyListeners(); // the picker's ticks, even when the colours stay
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_choiceKey, choice.name);
      await prefs.setString(_lightKey, lightPreset.id);
      await prefs.setString(_darkKey, darkPreset.id);
      await prefs.setString(_key, _wanted.id);
    } catch (_) {}
  }

  void _show() {
    final p = _wanted;
    if (p.id == value.id) return;
    _apply(p);
    // Widgets read AppColors directly, so rebuild every element (keeps all state & navigation).
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }
    WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
  }

  void _apply(AppPalette p) {
    AppColors.palette = p;
    value = p;
    SystemChrome.setSystemUIOverlayStyle(AppTheme.overlay);
  }
}

class AppTheme {
  /// Every screen starts with the dark header bar, so status icons are light.
  static SystemUiOverlayStyle get overlay => SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: AppColors.palette.isDark ? Brightness.light : Brightness.dark,
      );

  /// Splash and sign-in: a light or dark sheet instead of the header bar.
  static SystemUiOverlayStyle sheetOverlay(Brightness b) => overlay.copyWith(
        statusBarIconBrightness: b == Brightness.dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: b,
        systemNavigationBarIconBrightness: b == Brightness.dark ? Brightness.light : Brightness.dark,
      );

  static ThemeData get theme {
    final p = AppColors.palette;
    final scheme = (p.isDark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
      primary: p.accent, onPrimary: AppColors.onAccent, secondary: p.accent, onSecondary: AppColors.onAccent,
      surface: p.bgCard, onSurface: p.textPrimary, onSurfaceVariant: p.textSecondary, error: p.accent3,
      outline: p.line, outlineVariant: p.line, surfaceTint: Colors.transparent,
      secondaryContainer: p.accent.withValues(alpha: 0.12), onSecondaryContainer: p.accent,
    );
    const btnShape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8)));
    const btnText = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600);
    const btnPad = EdgeInsets.symmetric(horizontal: 18, vertical: 12);
    OutlineInputBorder field(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      scaffoldBackgroundColor: p.bg,
      colorScheme: scheme,
      canvasColor: p.bgCard,
      // InkSparkle runs a shader on every tap; the plain ripple is far cheaper.
      splashFactory: InkRipple.splashFactory,
      splashColor: p.accent.withValues(alpha: 0.06),
      highlightColor: p.accent.withValues(alpha: 0.04),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: SlideInTransition(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
      dialogTheme: DialogThemeData(
        backgroundColor: p.bgCard,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
        titleTextStyle: AppText.heading,
        contentTextStyle: AppText.sub.copyWith(fontSize: 14),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.bgCard,
        modalElevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
      ),
      popupMenuTheme: PopupMenuThemeData(color: p.bgCard, elevation: 3),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xFF1E2A38),
        contentTextStyle: TextStyle(color: Colors.white, fontSize: 13.5),
        actionTextColor: Color(0xFF9CC5F7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
      ),
      dividerColor: p.line,
      dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(
        iconColor: p.textSecondary,
        titleTextStyle: AppText.title.copyWith(fontWeight: FontWeight.w500),
        subtitleTextStyle: AppText.meta,
      ),
      textTheme: TextTheme(
        displaySmall: AppText.hero, headlineMedium: AppText.hero.copyWith(fontSize: 24), headlineSmall: AppText.hero.copyWith(fontSize: 20),
        titleLarge: AppText.heading, titleMedium: AppText.title, titleSmall: AppText.title.copyWith(fontSize: 14),
        bodyLarge: AppText.body.copyWith(fontSize: 15), bodyMedium: AppText.body, bodySmall: AppText.meta,
        labelLarge: btnText, labelMedium: AppText.meta, labelSmall: AppText.meta.copyWith(fontSize: 11),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.header, foregroundColor: Colors.white, elevation: 0, scrolledUnderElevation: 0,
        centerTitle: false, systemOverlayStyle: overlay,
        titleTextStyle: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.accent, unselectedLabelColor: p.textSecondary, indicatorColor: p.accent,
        dividerColor: p.line, indicatorSize: TabBarIndicatorSize.label,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: AppColors.onAccent,
            shape: btnShape, textStyle: btnText, padding: btnPad),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(foregroundColor: p.accent, side: BorderSide(color: p.accent.withValues(alpha: 0.45)),
            shape: btnShape, textStyle: btnText, padding: btnPad),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.accent, textStyle: btnText, shape: btnShape)),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.accent, foregroundColor: AppColors.onAccent, elevation: 2, highlightElevation: 3,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(3), radius: const Radius.circular(2),
        thumbColor: WidgetStatePropertyAll(p.textMuted.withValues(alpha: 0.45)),
      ),
      cardTheme: CardThemeData(
        color: p.bgCard, elevation: 0, margin: EdgeInsets.zero, surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(btnShape),
          side: WidgetStatePropertyAll(BorderSide(color: p.line)),
          backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.bgCard),
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.onAccent : p.textSecondary),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.bgCard, selectedColor: p.accent, showCheckmark: false,
        side: BorderSide(color: p.line),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
        // filter chips ask this one also when selected
        labelStyle: TextStyle(
            color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.onAccent : p.textSecondary),
            fontSize: 13, fontWeight: FontWeight.w500),
        secondaryLabelStyle: TextStyle(color: AppColors.onAccent, fontSize: 13, fontWeight: FontWeight.w600),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: p.inputFill,
        border: field(p.line), enabledBorder: field(p.line), focusedBorder: field(p.accent, 1.5),
        errorBorder: field(p.accent3), focusedErrorBorder: field(p.accent3, 1.5),
        hintStyle: TextStyle(color: p.textMuted, fontSize: 14.5),
        labelStyle: TextStyle(color: p.textSecondary, fontSize: 14.5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent, linearTrackColor: p.line),
    );
  }

  /// A full-width section on the grey band.
  static BoxDecoration sectionCard({double radius = 0}) => BoxDecoration(color: AppColors.bgCard);
}

/// New page slides in from the right over a still page. Only moves layers
/// (no fades, blurs or shadows), so it stays at full frame rate on slow GPUs.
class SlideInTransition extends PageTransitionsBuilder {
  const SlideInTransition();
  static final _in = Tween(begin: const Offset(1, 0), end: Offset.zero);
  static final _out = Tween(begin: Offset.zero, end: const Offset(-0.22, 0));

  /// Fast away, long soft landing, like a spring without the bounce.
  static const _spring = Cubic(0.2, 0.9, 0.25, 1);

  @override
  Duration get transitionDuration => const Duration(milliseconds: 340);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 240);

  /// The page below moves aside a little when another one slides over it.
  static Widget parallax(Animation<double> a, Widget child) =>
      SlideTransition(position: _out.animate(CurvedAnimation(parent: a, curve: _spring, reverseCurve: Curves.easeInCubic)), child: child);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return parallax(
      secondaryAnimation,
      SlideTransition(position: _in.animate(CurvedAnimation(parent: animation, curve: _spring, reverseCurve: Curves.easeInCubic)), child: child),
    );
  }
}

/// Lists stop at their end. Android would stretch the whole page there, which
/// looks like a fault on text and costs a full-screen effect on every frame.
class AppScroll extends MaterialScrollBehavior {
  const AppScroll();
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const ClampingScrollPhysics();
}
