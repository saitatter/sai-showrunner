import 'package:material_ui/material_ui.dart';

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
  final textTheme = _scaledTextTheme(
    ThemeData.dark(useMaterial3: true).textTheme,
  );

  const buttonPrimaryBg = ShowRunnerColors.accent;
  const buttonPrimaryHoverBg = ShowRunnerColors.accentHover;
  const buttonPrimaryPressedBg = Color(0xff594ad6);
  const buttonPrimaryFg = Color(0xffffffff);
  const buttonSecondaryBg = Color(0xff252936);
  const buttonSecondaryHoverBg = Color(0xff353c50);
  const buttonSecondaryPressedBg = Color(0xff2d3344);
  const buttonSecondaryBorder = Color(0xff3e4559);
  const buttonSecondaryHoverBorder = Color(0xff677294);
  const buttonSecondaryFg = Color(0xffe4e8f2);
  const buttonDisabledBg = Color(0xff262a35);
  const buttonDisabledFg = Color(0xff7d859c);
  const dialogSurface = Color(0xff181b22);
  const dialogBorder = Color(0xff32384a);
  final menuShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(4),
    side: const BorderSide(color: dialogBorder),
  );

  final pointerCursor = WidgetStateProperty.resolveWith<MouseCursor>((states) {
    if (states.contains(WidgetState.disabled)) return SystemMouseCursors.basic;
    return SystemMouseCursors.click;
  });

  final secondaryButtonStyle = ButtonStyle(
    mouseCursor: pointerCursor,
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return buttonDisabledBg;
      if (states.contains(WidgetState.pressed)) return buttonSecondaryPressedBg;
      if (states.contains(WidgetState.hovered)) return buttonSecondaryHoverBg;
      return buttonSecondaryBg;
    }),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return buttonDisabledFg;
      if (states.contains(WidgetState.hovered)) return Colors.white;
      return buttonSecondaryFg;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return const BorderSide(color: Color(0xff303545));
      }
      if (states.contains(WidgetState.hovered)) {
        return const BorderSide(color: buttonSecondaryHoverBorder);
      }
      return const BorderSide(color: buttonSecondaryBorder);
    }),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    splashFactory: NoSplash.splashFactory,
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
  );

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
    hoverColor: const Color(0x266b5ce7),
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
      color: const Color(0xff14161c),
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: const BorderSide(color: Color(0xff242834)),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: Color(0xff242834),
      thickness: 1,
      space: 1,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0xff1d212c),
      selectedColor: const Color(0x336b5ce7),
      side: const BorderSide(color: Color(0xff32384a)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      labelStyle: const TextStyle(color: Color(0xffe4e8f2), fontSize: 13),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: dialogSurface,
      surfaceTintColor: Colors.transparent,
      menuPadding: EdgeInsets.zero,
      shape: menuShape,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: ShowRunnerTypography.uiFontFamily,
          fontSize: 13.5,
          color: states.contains(WidgetState.disabled)
              ? const Color(0xff555d70)
              : const Color(0xffe4e8f2),
        ),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        backgroundColor: const WidgetStatePropertyAll(dialogSurface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(menuShape),
      ),
    ),
    menuButtonTheme: const MenuButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(0, 32)),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        overlayColor: WidgetStatePropertyAll(ShowRunnerColors.accentSoft),
      ),
    ),
    listTileTheme: ListTileThemeData(mouseCursor: pointerCursor),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        mouseCursor: pointerCursor,
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return buttonDisabledBg;
          if (states.contains(WidgetState.pressed)) {
            return buttonPrimaryPressedBg;
          }
          if (states.contains(WidgetState.hovered)) return buttonPrimaryHoverBg;
          return buttonPrimaryBg;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return buttonDisabledFg;
          return buttonPrimaryFg;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        splashFactory: NoSplash.splashFactory,
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(style: secondaryButtonStyle),
    textButtonTheme: TextButtonThemeData(style: secondaryButtonStyle),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        mouseCursor: pointerCursor,
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered)) {
            return const Color(0xff2e3446);
          }
          return Colors.transparent;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        splashFactory: NoSplash.splashFactory,
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      mouseCursor: pointerCursor,
      // An empty icon keeps the thumb the same size in both states.
      thumbIcon: const WidgetStatePropertyAll(Icon(null)),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return buttonDisabledFg;
        if (states.contains(WidgetState.selected)) return Colors.white;
        return const Color(0xffb4bbcc);
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return buttonDisabledBg;
        final hovered = states.contains(WidgetState.hovered);
        if (states.contains(WidgetState.selected)) {
          return hovered ? buttonPrimaryHoverBg : buttonPrimaryBg;
        }
        return hovered ? buttonSecondaryHoverBg : ShowRunnerColors.controlTrack;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.transparent
            : ShowRunnerColors.controlTrackBorder,
      ),
      trackOutlineWidth: const WidgetStatePropertyAll(1),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashRadius: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xff181b22),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: Color(0xff2c3140)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: Color(0xff2c3140)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: Color(0xff7c6df0), width: 1.5),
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
