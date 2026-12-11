import 'package:flutter/material.dart';

class AppTheme {
  const AppTheme._();

  // SnakeCare AI Design System — Calm Clinical Authority tokens
  static const Color primary = Color(0xFF973311);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFB84A27);
  static const Color onPrimaryContainer = Color(0xFFFFECE7);
  static const Color primaryFixed = Color(0xFFFFDAD0);
  static const Color primaryFixedDim = Color(0xFFFFB59F);
  static const Color onPrimaryFixed = Color(0xFF3A0B00);
  static const Color onPrimaryFixedVariant = Color(0xFF792304);

  static const Color secondary = Color(0xFF1D6A51);
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color secondaryContainer = Color(0xFFA7F2D2);
  static const Color onSecondaryContainer = Color(0xFF003828);
  static const Color secondaryFixed = Color(0xFFA7F2D2);
  static const Color secondaryFixedDim = Color(0xFF8CD5B7);
  static const Color onSecondaryFixed = Color(0xFF002116);
  static const Color onSecondaryFixedVariant = Color(0xFF00513B);

  static const Color tertiary = Color(0xFF005C7A);
  static const Color onTertiary = Color(0xFFFFFFFF);
  static const Color tertiaryContainer = Color(0xFFE1F3FF);
  static const Color onTertiaryContainer = Color(0xFF003547);
  static const Color tertiaryFixed = Color(0xFFC5E7FF);
  static const Color tertiaryFixedDim = Color(0xFF7DD1FA);
  static const Color onTertiaryFixed = Color(0xFF001E2B);
  static const Color onTertiaryFixedVariant = Color(0xFF00455D);

  static const Color error = Color(0xFFBA1A1A);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color emergencyRed = Color(0xFFBA1A1A);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color onErrorContainer = Color(0xFF93000A);
  static const Color warningAmber = Color(0xFFB45309);
  static const Color warningContainer = Color(0xFFFEF3C7);
  static const Color onWarningContainer = Color(0xFF78350F);

  static const Color surface = Color(0xFFFCF9F7);
  static const Color surfaceContainerLow = Color(0xFFF6F3F1);
  static const Color surfaceContainer = Color(0xFFF0EDEB);
  static const Color surfaceContainerHigh = Color(0xFFEAE8E6);
  static const Color surfaceContainerHighest = Color(0xFFE5E2E0);
  static const Color surfaceVariant = Color(0xFFFCDCD3);
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color onSurface = Color(0xFF1B1C1B);
  static const Color onSurfaceVariant = Color(0xFF57423C);
  static const Color outline = Color(0xFF8B716A);
  static const Color outlineVariant = Color(0xFFDEC0B8);

  // Backwards-compatible aliases used by existing feature screens
  static const Color primaryBlue = primary;
  static const Color successGreen = secondary;
  static const Color warningOrange = warningAmber;
  static const Color background = surface;
  static const Color textDark = onSurface;

  static ThemeData get light => _theme(Brightness.light);
  static ThemeData get dark => _theme(Brightness.dark);

  static ThemeData _theme(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final colors = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
    ).copyWith(
      primary: isLight ? primary : const Color(0xFFFFB59F),
      onPrimary: isLight ? Colors.white : const Color(0xFF5E1600),
      primaryContainer: primaryContainer,
      onPrimaryContainer: onPrimaryContainer,
      secondary: isLight ? secondary : const Color(0xFF8CD5B7),
      onSecondary: isLight ? Colors.white : const Color(0xFF003828),
      secondaryContainer:
          isLight ? secondaryContainer : const Color(0xFF005941),
      onSecondaryContainer:
          isLight ? onSecondaryContainer : const Color(0xFFA7F2D2),
      tertiary: isLight ? tertiary : const Color(0xFF7DD1FA),
      onTertiary: isLight ? Colors.white : const Color(0xFF003547),
      tertiaryContainer:
          isLight ? tertiaryContainer : const Color(0xFF004D66),
      onTertiaryContainer:
          isLight ? onTertiaryContainer : const Color(0xFFE1F3FF),
      error: isLight ? emergencyRed : const Color(0xFFFFB4AB),
      onError: isLight ? Colors.white : const Color(0xFF690005),
      errorContainer: isLight ? errorContainer : const Color(0xFF93000A),
      onErrorContainer: isLight ? onErrorContainer : const Color(0xFFFFDAD6),
      surface: isLight ? surface : const Color(0xFF131313),
      onSurface: isLight ? onSurface : const Color(0xFFE5E2E0),
      onSurfaceVariant: isLight ? onSurfaceVariant : const Color(0xFFDEC0B8),
      outline: isLight ? outline : const Color(0xFFA68B83),
      outlineVariant: isLight ? outlineVariant : const Color(0xFF57423C),
    );

    final cardColor =
        isLight ? surfaceContainerLowest : const Color(0xFF1B1C1B);
    final inputFill =
        isLight ? surfaceContainerLowest : const Color(0xFF20201F);
    final inputBorderColor =
        isLight ? outlineVariant : const Color(0xFF57423C);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: isLight ? surface : const Color(0xFF131313),
      appBarTheme: AppBarTheme(
        backgroundColor: cardColor,
        foregroundColor: isLight ? onSurface : const Color(0xFFE5E2E0),
        centerTitle: false,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: inputBorderColor.withValues(alpha: 0.4)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: inputBorderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: inputBorderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          side: BorderSide(color: inputBorderColor),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        indicatorColor: colors.primary.withValues(alpha: 0.14),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.primary : colors.onSurfaceVariant,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardColor,
        indicatorColor: colors.primary.withValues(alpha: 0.14),
        selectedIconTheme: IconThemeData(color: colors.primary),
        unselectedIconTheme: IconThemeData(color: colors.onSurfaceVariant),
        selectedLabelTextStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: colors.primary,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }
}
