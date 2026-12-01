import 'package:flutter/material.dart';

/// Design tokens for FaceScan, mirroring the approved mockup (v2).
///
/// Two palettes — clinical light and low-light dark — both built around a
/// single calm teal accent. No gradients, no neon: this is a measuring tool,
/// not a marketing page.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.scrim,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accent;
  final Color accentSoft;
  final Color onAccent;

  /// Dimming layer painted outside the face guide in the viewfinder.
  final Color scrim;

  static const light = AppPalette(
    bg: Color(0xFFF5F7F8),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEDF1F2),
    border: Color(0xFFDDE3E5),
    textPrimary: Color(0xFF16232A),
    textSecondary: Color(0xFF5C6B72),
    textTertiary: Color(0xFF93A1A7),
    accent: Color(0xFF0F766E),
    accentSoft: Color(0xFFE3F1EF),
    onAccent: Color(0xFFFFFFFF),
    scrim: Color(0x59080C0F),
  );

  static const dark = AppPalette(
    bg: Color(0xFF0F1417),
    surface: Color(0xFF171E22),
    surface2: Color(0xFF1F282D),
    border: Color(0xFF2A3439),
    textPrimary: Color(0xFFEAF0F1),
    textSecondary: Color(0xFF9AA9AF),
    textTertiary: Color(0xFF67767C),
    accent: Color(0xFF5EEAD4),
    accentSoft: Color(0xFF123230),
    onAccent: Color(0xFF08201E),
    scrim: Color(0x80000000),
  );

  bool get isDark => bg.computeLuminance() < 0.2;

  @override
  AppPalette copyWith({
    Color? bg,
    Color? surface,
    Color? surface2,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? accent,
    Color? accentSoft,
    Color? onAccent,
    Color? scrim,
  }) {
    return AppPalette(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccent: onAccent ?? this.onAccent,
      scrim: scrim ?? this.scrim,
    );
  }

  @override
  AppPalette lerp(covariant AppPalette? other, double t) {
    if (other == null) return this;
    return AppPalette(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surface2: Color.lerp(surface2, other.surface2, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
    );
  }
}

extension PaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}

class AppTheme {
  static ThemeData get light => _build(AppPalette.light, Brightness.light);
  static ThemeData get dark => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness brightness) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Poppins',
    );

    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      colorScheme: base.colorScheme.copyWith(
        brightness: brightness,
        primary: p.accent,
        onPrimary: p.onAccent,
        secondary: p.accent,
        onSecondary: p.onAccent,
        surface: p.surface,
        onSurface: p.textPrimary,
        outline: p.border,
        outlineVariant: p.border,
        error: const Color(0xFFB3261E),
        onError: Colors.white,
      ),
      textTheme: base.textTheme
          .apply(
            fontFamily: 'Poppins',
            bodyColor: p.textPrimary,
            displayColor: p.textPrimary,
          )
          .copyWith(
            bodyMedium: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 14,
              height: 1.5,
              color: p.textPrimary,
            ),
          ),
      extensions: <ThemeExtension<dynamic>>[p],
      splashFactory: InkSparkle.splashFactory,
    );
  }
}