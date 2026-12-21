import 'package:flutter/material.dart';

import '../design_system/tokens/tokens.dart';
import 'feedback.dart';

const showRunnerWindowSize = Size(1440, 900);
const showRunnerMinimumWindowSize = Size(1100, 700);

ThemeData buildShowRunnerTheme() {
  final colorScheme =
      ColorScheme.dark(
        primary: ShowRunnerColors.primary,
        onPrimary: ShowRunnerColors.primaryText,
        secondary: ShowRunnerColors.secondary,
        onSecondary: ShowRunnerColors.primaryText,
        surface: ShowRunnerColors.background,
        onSurface: ShowRunnerColors.text,
        error: ShowRunnerColors.error,
        onError: ShowRunnerColors.primaryText,
      ).copyWith(
        surfaceContainerLowest: ShowRunnerColors.surface0,
        surfaceContainerLow: ShowRunnerColors.surfaceB,
        surfaceContainer: ShowRunnerColors.surfaceA,
        surfaceContainerHigh: ShowRunnerColors.surfaceSection,
        surfaceContainerHighest: ShowRunnerColors.surfaceD,
        onSurfaceVariant: ShowRunnerColors.textSecondary,
        outline: ShowRunnerColors.surfaceBorder,
        outlineVariant: ShowRunnerColors.surfaceBorder,
      );
  final controlFill = ShowRunnerColors.surfaceC;
  final textTheme = _scaledTextTheme(
    ThemeData.dark(useMaterial3: true).textTheme,
  );

  const buttonPrimaryBg = Color(0xff6b5ce7);
  const buttonPrimaryFg = Color(0xffffffff);
  const buttonSecondaryBg = Color(0xff252936);
  const buttonSecondaryBorder = Color(0xff3e4559);
  const buttonSecondaryFg = Color(0xffe4e8f2);
  const buttonDisabledBg = Color(0xff262a35);
  const buttonDisabledFg = Color(0xff7d859c);
  const dialogSurface = Color(0xff181b22);
  const dialogBorder = Color(0xff32384a);

  return ThemeData(
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: ShowRunnerColors.background,
    fontFamily: ShowRunnerTypography.uiFontFamily,
    textTheme: textTheme,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    focusColor: colorScheme.primary.withValues(alpha: 0.24),
    dialogTheme: DialogThemeData(
      backgroundColor: dialogSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: dialogBorder),
      ),
    ),
    cardTheme: CardThemeData(
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: ShowRunnerColors.surfaceBorder),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: dialogSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: dialogBorder),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: buttonPrimaryBg,
        foregroundColor: buttonPrimaryFg,
        disabledBackgroundColor: buttonDisabledBg,
        disabledForegroundColor: buttonDisabledFg,
        splashFactory: NoSplash.splashFactory,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: buttonSecondaryBg,
        foregroundColor: buttonSecondaryFg,
        disabledForegroundColor: buttonDisabledFg,
        side: const BorderSide(color: buttonSecondaryBorder),
        splashFactory: NoSplash.splashFactory,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        backgroundColor: buttonSecondaryBg,
        foregroundColor: buttonSecondaryFg,
        disabledForegroundColor: buttonDisabledFg,
        side: const BorderSide(color: buttonSecondaryBorder),
        splashFactory: NoSplash.splashFactory,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        splashFactory: NoSplash.splashFactory,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: controlFill,
      border: const OutlineInputBorder(
        borderSide: BorderSide(color: ShowRunnerColors.surfaceBorder),
      ),
      enabledBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: ShowRunnerColors.surfaceBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: colorScheme.primary, width: 2),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: ShowRunnerColors.surfaceB,
      selectedIconTheme: IconThemeData(color: colorScheme.primary),
      selectedLabelTextStyle: TextStyle(color: colorScheme.primary),
      indicatorColor: colorScheme.primaryContainer,
    ),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 450),
    ),
  );
}

TextTheme _scaledTextTheme(TextTheme base) => TextTheme(
  displayLarge: _scaleTextStyle(base.displayLarge),
  displayMedium: _scaleTextStyle(base.displayMedium),
  displaySmall: _scaleTextStyle(base.displaySmall),
  headlineLarge: _scaleTextStyle(base.headlineLarge),
  headlineMedium: _scaleTextStyle(base.headlineMedium),
  headlineSmall: _scaleTextStyle(base.headlineSmall),
  titleLarge: _scaleTextStyle(base.titleLarge),
  titleMedium: _scaleTextStyle(base.titleMedium),
  titleSmall: _scaleTextStyle(base.titleSmall),
  bodyLarge: _scaleTextStyle(base.bodyLarge),
  bodyMedium: _scaleTextStyle(base.bodyMedium),
  bodySmall: _scaleTextStyle(base.bodySmall),
  labelLarge: _scaleTextStyle(base.labelLarge),
  labelMedium: _scaleTextStyle(base.labelMedium),
  labelSmall: _scaleTextStyle(base.labelSmall),
);

TextStyle? _scaleTextStyle(TextStyle? style) {
  if (style == null) return null;
  final fontSize = style.fontSize;
  return style.copyWith(
    fontFamily: ShowRunnerTypography.uiFontFamily,
    fontSize: fontSize == null ? null : fontSize * 1.06,
  );
}

Widget showRunnerAppFrame(BuildContext context, Widget? child) {
  return Semantics(
    container: true,
    label: 'ShowRunner desktop application',
    child: ShowRunnerToastHost(
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: FocusScope(
          autofocus: true,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
  );
}
