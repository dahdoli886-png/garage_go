import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class GarageColors {
  // Core palette from the approved Customer Analytics screen.
  static const background = Color(0xFF060E1B);
  static const surface = Color(0xFF071C2A);
  static const surfaceRaised = Color(0xFF102837);
  static const border = Color(0xFF1A3042);
  static const outline = Color(0xFF56738B);
  static const textPrimary = Color(0xFFE8EDF5);
  static const textSecondary = Color(0xFFA5B5C7);
  static const textDisabled = Color(0xFF8293A5);
  static const accent = Color(0xFFFF9B33);
  static const onAccent = background;
  static const accentLight = Color(0xFFFFAD52);
  static const accentStrong = Color(0xFFFF7916);
  static const accentTint = Color(0xFF3A281F);

  static const success = Color(0xFF34D399);
  static const successStrong = Color(0xFF10B981);
  static const warning = accent;
  static const error = Color(0xFFF87171);
  static const info = Color(0xFF7CC4F4);
  static const successSurface = Color(0xFF12342E);
  static const warningSurface = accentTint;
  static const errorSurface = Color(0xFF43242D);

  // Keep the approved chart's partial-total gradient distinct.
  static const chartPartialTop = Color(0xFFC27837);
  static const chartPartialBottom = Color(0xFF964215);
}

class GaragePalette {
  const GaragePalette._({
    this.background = GarageColors.background,
    this.surface = GarageColors.surface,
    this.surfaceRaised = GarageColors.surfaceRaised,
    this.border = GarageColors.border,
    this.outline = GarageColors.outline,
    this.textPrimary = GarageColors.textPrimary,
    this.textSecondary = GarageColors.textSecondary,
    this.textDisabled = GarageColors.textDisabled,
    this.accentTint = GarageColors.accentTint,
    this.successSurface = GarageColors.successSurface,
    this.warningSurface = GarageColors.warningSurface,
    this.errorSurface = GarageColors.errorSurface,
    this.isLight = false,
  });

  static const dark = GaragePalette._();
  static const light = GaragePalette._(
    background: Color(0xFFFFFFFF),
    surface: Color(0xFFF5F7FA),
    surfaceRaised: Color(0xFFF5F7FA),
    border: Color(0xFFE2E8F0),
    outline: Color(0xFF64748B),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    textDisabled: Color(0xFF64748B),
    accentTint: Color(0xFFFFEBCD),
    successSurface: Color(0xFFE6FAF2),
    warningSurface: Color(0xFFFFEBCD),
    errorSurface: Color(0xFFFFEEEE),
    isLight: true,
  );

  final Color background,
      surface,
      surfaceRaised,
      border,
      outline,
      textPrimary,
      textSecondary,
      textDisabled,
      accentTint,
      successSurface,
      warningSurface,
      errorSurface;
  final bool isLight;

  Color get accent => GarageColors.accent;
  Color get accentFill => accent;
  Color get iconSurface => accent.withValues(alpha: 0.15);
  Color get onAccent => GarageColors.onAccent;
  Color get accentLight => GarageColors.accentLight;
  Color get accentStrong => GarageColors.accentStrong;
  Color get success => GarageColors.success;
  Color get successStrong => GarageColors.successStrong;
  Color get warning => GarageColors.warning;
  Color get error => GarageColors.error;
  Color get info => GarageColors.info;
  Color get chartPartialTop => GarageColors.chartPartialTop;
  Color get chartPartialBottom => GarageColors.chartPartialBottom;
}

extension GarageThemeContext on BuildContext {
  GaragePalette get garageColors => Theme.of(this).brightness == Brightness.dark
      ? GaragePalette.dark
      : GaragePalette.light;
}

abstract final class GarageTheme {
  static final dark = _build(GaragePalette.dark);
  static final light = _build(GaragePalette.light);

  static ThemeData _build(GaragePalette colors) {
    final scheme = colors.isLight ? ColorScheme.light : ColorScheme.dark;
    return ThemeData(
      colorScheme: scheme(
        primary: colors.accentFill,
        onPrimary: colors.onAccent,
        primaryContainer: colors.accentTint,
        onPrimaryContainer: colors.textPrimary,
        secondary: colors.accentFill,
        onSecondary: colors.onAccent,
        secondaryContainer: colors.accentTint,
        onSecondaryContainer: colors.textPrimary,
        tertiary: colors.info,
        onTertiary: colors.onAccent,
        surface: colors.surface,
        onSurface: colors.textPrimary,
        onSurfaceVariant: colors.textSecondary,
        surfaceContainerLow: colors.surface,
        surfaceContainer: colors.surface,
        surfaceContainerHigh: colors.surfaceRaised,
        surfaceContainerHighest: colors.surfaceRaised,
        outline: colors.outline,
        outlineVariant: colors.border,
        error: colors.error,
        onError: colors.onAccent,
        errorContainer: colors.errorSurface,
        onErrorContainer: colors.textPrimary,
      ),
      scaffoldBackgroundColor: colors.background,
      disabledColor: colors.textDisabled,
      dividerColor: colors.border,
      appBarTheme: AppBarThemeData(
        backgroundColor: colors.surface,
        foregroundColor: colors.textPrimary,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: colors.isLight
              ? Brightness.dark
              : Brightness.light,
          statusBarBrightness: colors.isLight
              ? Brightness.light
              : Brightness.dark,
          systemNavigationBarColor: colors.background,
          systemNavigationBarIconBrightness: colors.isLight
              ? Brightness.dark
              : Brightness.light,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: colors.surface,
        selectedItemColor: colors.accent,
        unselectedItemColor: colors.textSecondary,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.accentTint,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        modalBackgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colors.surfaceRaised,
        hintStyle: TextStyle(color: colors.textSecondary),
        labelStyle: TextStyle(color: colors.textSecondary),
        floatingLabelStyle: TextStyle(color: colors.accent),
        errorStyle: TextStyle(color: colors.error),
        border: UnderlineInputBorder(
          borderSide: BorderSide(color: colors.outline),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.accent,
        selectionColor: colors.accent.withValues(alpha: 0.32),
        selectionHandleColor: colors.accent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.accentFill,
          foregroundColor: colors.onAccent,
          disabledBackgroundColor: colors.surfaceRaised,
          disabledForegroundColor: colors.textDisabled,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.accentFill,
          foregroundColor: colors.onAccent,
          disabledBackgroundColor: colors.surfaceRaised,
          disabledForegroundColor: colors.textDisabled,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.accent,
          disabledForegroundColor: colors.textDisabled,
          side: BorderSide(color: colors.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.accent,
          disabledForegroundColor: colors.textDisabled,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.accentFill,
        foregroundColor: colors.onAccent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.surfaceRaised,
        contentTextStyle: TextStyle(color: colors.textPrimary),
        actionTextColor: colors.accent,
      ),
    );
  }
}
