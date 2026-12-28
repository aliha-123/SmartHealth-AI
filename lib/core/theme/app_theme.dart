import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../data/models.dart';

/// SmartHealth AI design system: calm hospital teal + navy, generous spacing, rounded cards,
/// accessible contrast in light and dark mode.
class AppColors {
  static const teal = Color(0xFF0E7C86);
  static const tealDark = Color(0xFF0A5F67);
  static const tealLight = Color(0xFFE3F4F5);
  static const navy = Color(0xFF0B2545);
  static const ink = Color(0xFF13293D);
  static const muted = Color(0xFF5B6B7C);
  static const bg = Color(0xFFF4F8FA);
  static const card = Colors.white;
  static const line = Color(0xFFE2E9EF);

  static const green = Color(0xFF1F7A45);
  static const greenBg = Color(0xFFE6F4EC);
  static const amber = Color(0xFFB7791F);
  static const amberBg = Color(0xFFFDF3DC);
  static const red = Color(0xFFC53030);
  static const redBg = Color(0xFFFDE8E8);

  // dark
  static const dBg = Color(0xFF0B1620);
  static const dCard = Color(0xFF13222F);
  static const dCard2 = Color(0xFF1A2D3D);
  static const dLine = Color(0xFF233849);
  static const dText = Color(0xFFE6EEF4);
  static const dMuted = Color(0xFF93A6B6);
  static const dTeal = Color(0xFF34B3BD);

  /// One accent per module, used on icons and charts.
  static const module = {
    Module.diabetes: Color(0xFF6C4CD8),
    Module.bp: Color(0xFFE0565B),
    Module.anemia: Color(0xFFC2185B),
    Module.jaundice: Color(0xFFD69E2E),
    Module.respiratory: Color(0xFF2B7FD6),
    Module.checkin: Color(0xFF0E7C86),
  };

  /// A green (no urgent action) result whose score is 40+ is shown amber: "some risk, keep watch".
  static bool watch(Triage t, int? score) => t == Triage.green && score != null && score >= 40;
  static Color risk(Triage t, int? score) => watch(t, score) ? amber : triage(t);
  static Color riskBg(Triage t, int? score, Brightness b) => watch(t, score) ? triageBg(Triage.yellow, b) : triageBg(t, b);
  static Color triage(Triage t) => switch (t) { Triage.green => green, Triage.yellow => amber, Triage.red => red };
  static Color triageBg(Triage t, Brightness b) => b == Brightness.dark
      ? triage(t).withValues(alpha: 0.18)
      : switch (t) { Triage.green => greenBg, Triage.yellow => amberBg, Triage.red => redBg };
}

class AppTheme {
  static const radius = 20.0;

  static bool isRtl(String locale) => locale == 'ur' || locale == 'hnd';

  static String fontFor(String locale) => isRtl(locale) ? 'NotoNastaliqUrdu' : 'Poppins';

  static TextTheme _text(String font, Color ink, Color muted, bool rtl) {
    // Nastaliq script is tall: smaller sizes + more line height keep it readable.
    final h = rtl ? 1.9 : 1.35;
    double sz(double v) => rtl ? v * 0.92 : v;
    return TextTheme(
      displaySmall: TextStyle(fontFamily: font, fontSize: sz(34), fontWeight: FontWeight.w700, color: ink, height: h),
      headlineMedium: TextStyle(fontFamily: font, fontSize: sz(26), fontWeight: FontWeight.w700, color: ink, height: h),
      headlineSmall: TextStyle(fontFamily: font, fontSize: sz(22), fontWeight: FontWeight.w700, color: ink, height: h),
      titleLarge: TextStyle(fontFamily: font, fontSize: sz(19), fontWeight: FontWeight.w600, color: ink, height: h),
      titleMedium: TextStyle(fontFamily: font, fontSize: sz(16), fontWeight: FontWeight.w600, color: ink, height: h),
      titleSmall: TextStyle(fontFamily: font, fontSize: sz(14), fontWeight: FontWeight.w600, color: ink, height: h),
      bodyLarge: TextStyle(fontFamily: font, fontSize: sz(16), color: ink, height: h),
      bodyMedium: TextStyle(fontFamily: font, fontSize: sz(14.5), color: ink, height: h),
      bodySmall: TextStyle(fontFamily: font, fontSize: sz(12.5), color: muted, height: h),
      labelLarge: TextStyle(fontFamily: font, fontSize: sz(15), fontWeight: FontWeight.w600, height: rtl ? 1.6 : 1.2),
      labelMedium: TextStyle(fontFamily: font, fontSize: sz(13), fontWeight: FontWeight.w500, color: muted, height: rtl ? 1.6 : 1.2),
      labelSmall: TextStyle(fontFamily: font, fontSize: sz(11.5), fontWeight: FontWeight.w500, color: muted, height: rtl ? 1.6 : 1.2),
    );
  }

  static ThemeData light(String locale) => _build(Brightness.light, locale);
  static ThemeData dark(String locale) => _build(Brightness.dark, locale);

  static ThemeData _build(Brightness b, String locale) {
    final dark = b == Brightness.dark;
    final font = fontFor(locale);
    final rtl = isRtl(locale);
    final primary = dark ? AppColors.dTeal : AppColors.teal;
    final scheme = ColorScheme(
      brightness: b,
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: dark ? const Color(0xFF103F45) : AppColors.tealLight,
      onPrimaryContainer: dark ? AppColors.dText : AppColors.tealDark,
      secondary: dark ? const Color(0xFF8FB8DE) : AppColors.navy,
      onSecondary: Colors.white,
      secondaryContainer: dark ? AppColors.dCard2 : const Color(0xFFE7EEF7),
      onSecondaryContainer: dark ? AppColors.dText : AppColors.navy,
      tertiary: AppColors.amber,
      onTertiary: Colors.white,
      error: AppColors.red,
      onError: Colors.white,
      surface: dark ? AppColors.dCard : AppColors.card,
      onSurface: dark ? AppColors.dText : AppColors.ink,
      surfaceContainerLowest: dark ? AppColors.dBg : AppColors.bg,
      surfaceContainerLow: dark ? AppColors.dCard : const Color(0xFFF8FBFC),
      surfaceContainer: dark ? AppColors.dCard2 : const Color(0xFFEFF4F7),
      surfaceContainerHigh: dark ? const Color(0xFF203546) : const Color(0xFFE8EFF3),
      onSurfaceVariant: dark ? AppColors.dMuted : AppColors.muted,
      outline: dark ? AppColors.dLine : AppColors.line,
      outlineVariant: dark ? AppColors.dLine : AppColors.line,
    );
    final text = _text(font, scheme.onSurface, scheme.onSurfaceVariant, rtl);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      fontFamily: font,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surfaceContainerLowest,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surfaceContainerLowest,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius), side: BorderSide(color: scheme.outline.withValues(alpha: 0.7))),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 54),
          shape: shape,
          textStyle: text.labelLarge,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          shape: shape,
          side: BorderSide(color: scheme.outline),
          textStyle: text.labelLarge,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: text.labelLarge, shape: shape)),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? AppColors.dCard2 : const Color(0xFFF6F9FB),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.outline)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.outline)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: primary, width: 2)),
        labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: scheme.outline),
        labelStyle: text.labelMedium?.copyWith(color: scheme.onSurface),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(text.labelSmall?.copyWith(color: scheme.onSurface)),
        elevation: 0,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        selectedLabelTextStyle: text.labelMedium?.copyWith(color: primary),
        unselectedLabelTextStyle: text.labelMedium,
      ),
      dividerTheme: DividerThemeData(color: scheme.outline, space: 1),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        showDragHandle: true,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      sliderTheme: SliderThemeData(activeTrackColor: primary, thumbColor: primary, trackHeight: 6),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? primary : null),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      }),
    );
  }
}
