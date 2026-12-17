import 'package:flutter/material.dart';

// -------------------------------------------------------------
// ASCS Cafe Design System: Dark Roast (Default) & Morning Light
// -------------------------------------------------------------

// Legacy constants kept as fallback references during migration;
// widgets should prefer `AppColors.of(context)` / `context.colors`.
const kPrimary = Color(0xFF301102);
const kPrimaryDark = Color(0xFF1A110C);
const kPrimaryLight = Color(0xFFF6B99C);
const kSecondary = Color(0xFFFEF1E8);
const kSecondaryBorder = Color(0xFFD6C3BB);
const kBg = Color(0xFFFFF8F5);
const kSurface = Color(0xFFFFFFFF);
const kSuccess = Color(0xFF006D30);
const kDanger = Color(0xFFB91C1C);
const kBorder = Color(0xFFD6C3BB);
const kMuted = Color(0xFF51443E);
const kAdminDark = Color(0xFF1A110C);
const kAdminAccent = Color(0xFFF6B99C);

@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color tertiary;
  final Color onTertiary;
  final Color surface;
  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color outline;
  final Color outlineVariant;
  final Color success;
  final Color onSuccess;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color info;
  final Color onInfo;
  final Color error;
  final Color onError;

  const AppColors({
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.tertiary,
    required this.onTertiary,
    required this.surface,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outline,
    required this.outlineVariant,
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.info,
    required this.onInfo,
    required this.error,
    required this.onError,
  });

  static const light = AppColors(
    primary: Color(0xFF301102),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFF4A2511),
    onPrimaryContainer: Color(0xFFFFEDE6),
    secondary: Color(0xFF954912),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFFFDBC9),
    onSecondaryContainer: Color(0xFF321200),
    tertiary: Color(0xFF2F1200),
    onTertiary: Color(0xFFFFFFFF),
    surface: Color(0xFFFFF8F5),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFEF1E8),
    surfaceContainer: Color(0xFFF9EBE2),
    surfaceContainerHigh: Color(0xFFF3E6DD),
    surfaceContainerHighest: Color(0xFFEDE0D7),
    onSurface: Color(0xFF201A15),
    onSurfaceVariant: Color(0xFF51443E),
    outline: Color(0xFF84746D),
    outlineVariant: Color(0xFFD6C3BB),
    success: Color(0xFF006D30),
    onSuccess: Color(0xFFFFFFFF),
    successContainer: Color(0xFF95F8A7),
    onSuccessContainer: Color(0xFF00210A),
    warning: Color(0xFF904D00),
    onWarning: Color(0xFFFFFFFF),
    warningContainer: Color(0xFFFFDCC3),
    onWarningContainer: Color(0xFF2F1500),
    info: Color(0xFF006399),
    onInfo: Color(0xFFFFFFFF),
    error: Color(0xFFB91C1C),
    onError: Color(0xFFFFFFFF),
  );

  static const dark = AppColors(
    primary: Color(0xFFF6B99C),
    onPrimary: Color(0xFF4C2612),
    primaryContainer: Color(0xFF4A2511),
    onPrimaryContainer: Color(0xFFFFEDE6),
    secondary: Color(0xFFFFB688),
    onSecondary: Color(0xFF512400),
    secondaryContainer: Color(0xFF7E3B00),
    onSecondaryContainer: Color(0xFFFFEDE4),
    tertiary: Color(0xFFFBB893),
    onTertiary: Color(0xFF4E250B),
    surface: Color(0xFF1A110C),
    surfaceContainerLowest: Color(0xFF150C07),
    surfaceContainerLow: Color(0xFF231A13),
    surfaceContainer: Color(0xFF281D17),
    surfaceContainerHigh: Color(0xFF332821),
    surfaceContainerHighest: Color(0xFF3E322C),
    onSurface: Color(0xFFF2DFD5),
    onSurfaceVariant: Color(0xFFD6C3BB),
    outline: Color(0xFF9E8D86),
    outlineVariant: Color(0xFF51443E),
    success: Color(0xFF4AE176),
    onSuccess: Color(0xFF003915),
    successContainer: Color(0xFF005321),
    onSuccessContainer: Color(0xFF6BFF8F),
    warning: Color(0xFFFFB95F),
    onWarning: Color(0xFF472A00),
    warningContainer: Color(0xFF653E00),
    onWarningContainer: Color(0xFFFFDDB8),
    info: Color(0xFF7BD0FF),
    onInfo: Color(0xFF00354A),
    error: Color(0xFFFFB3AD),
    onError: Color(0xFF68000A),
  );

  static AppColors of(BuildContext context) {
    final ext = Theme.of(context).extension<AppColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  AppColors copyWith({
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? secondary,
    Color? onSecondary,
    Color? secondaryContainer,
    Color? onSecondaryContainer,
    Color? tertiary,
    Color? onTertiary,
    Color? surface,
    Color? surfaceContainerLowest,
    Color? surfaceContainerLow,
    Color? surfaceContainer,
    Color? surfaceContainerHigh,
    Color? surfaceContainerHighest,
    Color? onSurface,
    Color? onSurfaceVariant,
    Color? outline,
    Color? outlineVariant,
    Color? success,
    Color? onSuccess,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? info,
    Color? onInfo,
    Color? error,
    Color? onError,
  }) {
    return AppColors(
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      secondary: secondary ?? this.secondary,
      onSecondary: onSecondary ?? this.onSecondary,
      secondaryContainer: secondaryContainer ?? this.secondaryContainer,
      onSecondaryContainer: onSecondaryContainer ?? this.onSecondaryContainer,
      tertiary: tertiary ?? this.tertiary,
      onTertiary: onTertiary ?? this.onTertiary,
      surface: surface ?? this.surface,
      surfaceContainerLowest: surfaceContainerLowest ?? this.surfaceContainerLowest,
      surfaceContainerLow: surfaceContainerLow ?? this.surfaceContainerLow,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceContainerHigh: surfaceContainerHigh ?? this.surfaceContainerHigh,
      surfaceContainerHighest: surfaceContainerHighest ?? this.surfaceContainerHighest,
      onSurface: onSurface ?? this.onSurface,
      onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
      outline: outline ?? this.outline,
      outlineVariant: outlineVariant ?? this.outlineVariant,
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      info: info ?? this.info,
      onInfo: onInfo ?? this.onInfo,
      error: error ?? this.error,
      onError: onError ?? this.onError,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryContainer: Color.lerp(primaryContainer, other.primaryContainer, t)!,
      onPrimaryContainer: Color.lerp(onPrimaryContainer, other.onPrimaryContainer, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      onSecondary: Color.lerp(onSecondary, other.onSecondary, t)!,
      secondaryContainer: Color.lerp(secondaryContainer, other.secondaryContainer, t)!,
      onSecondaryContainer: Color.lerp(onSecondaryContainer, other.onSecondaryContainer, t)!,
      tertiary: Color.lerp(tertiary, other.tertiary, t)!,
      onTertiary: Color.lerp(onTertiary, other.onTertiary, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceContainerLowest: Color.lerp(surfaceContainerLowest, other.surfaceContainerLowest, t)!,
      surfaceContainerLow: Color.lerp(surfaceContainerLow, other.surfaceContainerLow, t)!,
      surfaceContainer: Color.lerp(surfaceContainer, other.surfaceContainer, t)!,
      surfaceContainerHigh: Color.lerp(surfaceContainerHigh, other.surfaceContainerHigh, t)!,
      surfaceContainerHighest: Color.lerp(surfaceContainerHighest, other.surfaceContainerHighest, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onSurfaceVariant: Color.lerp(onSurfaceVariant, other.onSurfaceVariant, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      outlineVariant: Color.lerp(outlineVariant, other.outlineVariant, t)!,
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      successContainer: Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer: Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer: Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
      info: Color.lerp(info, other.info, t)!,
      onInfo: Color.lerp(onInfo, other.onInfo, t)!,
      error: Color.lerp(error, other.error, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
    );
  }
}

extension AppColorsContextX on BuildContext {
  AppColors get colors => AppColors.of(this);
  bool get isDarkTheme => Theme.of(this).brightness == Brightness.dark;
}

ThemeData _buildBaseTheme(AppColors c, Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.primary,
    onPrimary: c.onPrimary,
    primaryContainer: c.primaryContainer,
    onPrimaryContainer: c.onPrimaryContainer,
    secondary: c.secondary,
    onSecondary: c.onSecondary,
    secondaryContainer: c.secondaryContainer,
    onSecondaryContainer: c.onSecondaryContainer,
    tertiary: c.tertiary,
    onTertiary: c.onTertiary,
    error: c.error,
    onError: c.onError,
    surface: c.surface,
    onSurface: c.onSurface,
    surfaceContainerLowest: isDark ? c.surfaceContainer : c.surfaceContainerLowest,
    surfaceContainerLow: c.surfaceContainerLow,
    surfaceContainer: c.surfaceContainer,
    surfaceContainerHigh: c.surfaceContainerHigh,
    surfaceContainerHighest: c.surfaceContainerHighest,
    onSurfaceVariant: c.onSurfaceVariant,
    outline: c.outline,
    outlineVariant: c.outlineVariant,
  );

  OutlineInputBorder border(Color col, {double width = 1.0}) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: col, width: width),
      );

  final cardBg = isDark ? c.surfaceContainer : c.surfaceContainerLowest;
  final inputFill = isDark ? c.surfaceContainerHigh : c.surfaceContainerLow;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.surface,
    fontFamily: 'Cairo',
    fontFamilyFallback: const ['Tajawal', 'sans-serif'],
    extensions: [c],
    textTheme: TextTheme(
      displayLarge: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 36, fontWeight: FontWeight.w700, height: 1.22),
      displayMedium: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 28, fontWeight: FontWeight.w700, height: 1.25),
      displaySmall: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 24, fontWeight: FontWeight.w700, height: 1.25),
      headlineLarge: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 28, fontWeight: FontWeight.w700, height: 1.28),
      headlineMedium: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 22, fontWeight: FontWeight.w700, height: 1.35),
      headlineSmall: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w700, height: 1.38),
      titleLarge: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w700),
      titleMedium: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.w600),
      titleSmall: TextStyle(color: c.onSurfaceVariant, fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600),
      bodyLarge: TextStyle(color: c.onSurface, fontFamily: 'Tajawal', fontSize: 16, fontWeight: FontWeight.w500, height: 1.5),
      bodyMedium: TextStyle(color: c.onSurface, fontFamily: 'Tajawal', fontSize: 14, fontWeight: FontWeight.w500, height: 1.45),
      bodySmall: TextStyle(color: c.onSurfaceVariant, fontFamily: 'Tajawal', fontSize: 12, fontWeight: FontWeight.w500, height: 1.35),
      labelLarge: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.w600),
      labelMedium: TextStyle(color: c.onSurfaceVariant, fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w600),
      labelSmall: TextStyle(color: c.onSurfaceVariant, fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w600),
    ),
    cardTheme: CardThemeData(
      color: cardBg,
      elevation: 0,
      shadowColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.outlineVariant, width: 1),
      ),
    ),
    dividerTheme: DividerThemeData(color: c.outlineVariant, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: cardBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.outlineVariant, width: 1),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surfaceContainerLow,
      selectedColor: c.primary,
      side: BorderSide(color: c.outlineVariant),
      labelStyle: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: inputFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: border(c.outlineVariant),
      enabledBorder: border(c.outlineVariant),
      focusedBorder: border(c.primary, width: 1.6),
      errorBorder: border(c.error),
      focusedErrorBorder: border(c.error, width: 1.6),
      hintStyle: TextStyle(color: c.onSurfaceVariant, fontFamily: 'Tajawal', fontSize: 14),
      labelStyle: TextStyle(color: c.onSurfaceVariant, fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w600),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        elevation: 0,
        shadowColor: Colors.transparent,
        minimumSize: const Size(64, 44),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.onSurface,
        backgroundColor: isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
        side: BorderSide(color: c.outlineVariant, width: 1),
        minimumSize: const Size(48, 42),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.primary,
        textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.surfaceContainerLow,
      foregroundColor: c.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(color: c.onSurface, fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.w700),
      iconTheme: IconThemeData(color: c.onSurface),
    ),
    dataTableTheme: DataTableThemeData(
      headingRowColor: WidgetStatePropertyAll(c.surfaceContainerLow),
      headingTextStyle: TextStyle(color: c.onSurfaceVariant, fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 12),
      dataTextStyle: TextStyle(color: c.onSurface, fontFamily: 'Tajawal', fontWeight: FontWeight.w500, fontSize: 13),
      dividerThickness: 1,
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(cardBg),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
  );
}

ThemeData buildDarkTheme() => _buildBaseTheme(AppColors.dark, Brightness.dark);
ThemeData buildLightTheme() => _buildBaseTheme(AppColors.light, Brightness.light);
ThemeData buildTheme() => buildDarkTheme();
