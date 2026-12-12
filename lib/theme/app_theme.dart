import 'package:flutter/material.dart';

import 'app_assets.dart';
import 'app_tokens.dart';

ThemeData buildDarkTheme() {
  return _buildTheme(AppTokens.dark, Brightness.dark);
}

ThemeData buildLightTheme() {
  return _buildTheme(AppTokens.light, Brightness.light);
}

ThemeData _buildTheme(AppTokens tokens, Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final colorScheme = ColorScheme.fromSeed(
    seedColor: tokens.accent,
    brightness: brightness,
  ).copyWith(
    primary: tokens.accent,
    onPrimary: Colors.white,
    primaryContainer: isDark
        ? tokens.accent.withValues(alpha: 0.24)
        : const Color(0xFFDCEBFF),
    onPrimaryContainer: isDark ? Colors.white : const Color(0xFF0F3268),
    secondary: AppTokens.cyanAccent,
    onSecondary: AppTokens.onLightBrick,
    secondaryContainer: tokens.surfaceVariant,
    onSecondaryContainer: tokens.textPrimary,
    surface: tokens.surface,
    onSurface: tokens.textPrimary,
    onSurfaceVariant: tokens.textSecondary,
    surfaceContainerHighest: tokens.surfaceVariant,
    outline: tokens.cardBorder,
    outlineVariant: tokens.cardBorder.withValues(alpha: 0.65),
    error: tokens.brickRed,
    onError: Colors.white,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: AppFonts.pixelChinese,
  );
  const blockShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
  );
  final interactiveOverlay = WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.pressed)) {
      return tokens.brickHighlight.withValues(alpha: 0.2);
    }
    if (states.contains(WidgetState.focused) ||
        states.contains(WidgetState.hovered)) {
      return tokens.brickHighlight.withValues(alpha: 0.1);
    }
    return Colors.transparent;
  });

  final textButtonForeground = isDark
      ? const Color(0xFF7BB3FF)
      : const Color(0xFF1A5FD9);

  final filledButtonStyle = ButtonStyle(
    shape: const WidgetStatePropertyAll(blockShape),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: tokens.brickYellow, width: 3);
      }
      return BorderSide.none;
    }),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
    ),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontFamily: AppFonts.pixelChinese,
        fontWeight: FontWeight.w700,
        fontSize: 15,
      ),
    ),
    minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
    elevation: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled) ||
          states.contains(WidgetState.pressed)) {
        return 0;
      }
      if (states.contains(WidgetState.focused) ||
          states.contains(WidgetState.hovered)) {
        return 4;
      }
      return 2;
    }),
    shadowColor: WidgetStatePropertyAll(
      tokens.hardShadow.withValues(alpha: 0.45),
    ),
    overlayColor: interactiveOverlay,
  );

  final outlinedButtonStyle = ButtonStyle(
    shape: const WidgetStatePropertyAll(blockShape),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return tokens.surfaceVariant.withValues(alpha: 0.5);
      }
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)) {
        return tokens.surfaceVariant;
      }
      return tokens.surface.withValues(alpha: 0.92);
    }),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return tokens.textSecondary.withValues(alpha: 0.55);
      }
      return tokens.textPrimary;
    }),
    iconColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return tokens.textSecondary.withValues(alpha: 0.55);
      }
      return tokens.textPrimary;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: tokens.accent, width: 3);
      }
      if (states.contains(WidgetState.hovered)) {
        return BorderSide(color: tokens.accent.withValues(alpha: 0.7), width: 2);
      }
      return BorderSide(color: tokens.cardBorder, width: 1.5);
    }),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
    ),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontFamily: AppFonts.pixelChinese,
        fontWeight: FontWeight.w700,
        fontSize: 15,
      ),
    ),
    minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
    elevation: const WidgetStatePropertyAll(0),
    overlayColor: interactiveOverlay,
  );

  final textButtonStyle = ButtonStyle(
    shape: const WidgetStatePropertyAll(blockShape),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused) ||
          states.contains(WidgetState.hovered)) {
        return tokens.accent.withValues(alpha: isDark ? 0.16 : 0.10);
      }
      return Colors.transparent;
    }),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return tokens.textSecondary.withValues(alpha: 0.5);
      }
      return textButtonForeground;
    }),
    iconColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return tokens.textSecondary.withValues(alpha: 0.5);
      }
      return textButtonForeground;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: tokens.accent, width: 2.5);
      }
      return BorderSide.none;
    }),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
    ),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontFamily: AppFonts.pixelChinese,
        fontWeight: FontWeight.w700,
        fontSize: 15,
      ),
    ),
    minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
    elevation: const WidgetStatePropertyAll(0),
    overlayColor: interactiveOverlay,
  );

  return base.copyWith(
    colorScheme: colorScheme,
    splashColor: tokens.brickHighlight.withValues(alpha: 0.18),
    highlightColor: tokens.brickHighlight.withValues(alpha: 0.1),
    focusColor: tokens.brickHighlight.withValues(alpha: 0.1),
    hoverColor: tokens.brickHighlight.withValues(alpha: 0.08),
    scaffoldBackgroundColor: tokens.background,
    canvasColor: tokens.background,
    extensions: [tokens],
    iconTheme: IconThemeData(color: tokens.textPrimary, size: 22),
    cardTheme: CardThemeData(
      color: tokens.surface,
      margin: EdgeInsets.zero,
      elevation: 3,
      shadowColor: tokens.accent.withValues(alpha: 0.16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.xl)),
        side: BorderSide(color: tokens.cardBorder, width: 1.5),
      ),
    ),
    listTileTheme: ListTileThemeData(
      textColor: tokens.textPrimary,
      iconColor: tokens.textSecondary,
      selectedColor: tokens.accent,
      selectedTileColor: tokens.accent.withValues(alpha: 0.14),
      titleTextStyle: TextStyle(
        fontFamily: AppFonts.pixelChinese,
        color: tokens.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: AppFonts.pixelChinese,
        color: tokens.textSecondary,
        fontSize: 13,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: tokens.surface,
      indicatorColor: tokens.accent.withValues(alpha: 0.18),
      selectedIconTheme: IconThemeData(color: tokens.accent),
      unselectedIconTheme: IconThemeData(color: tokens.textSecondary),
      selectedLabelTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: TextStyle(color: tokens.textSecondary),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: tokens.surfaceVariant,
      labelStyle: TextStyle(
        color: tokens.textSecondary,
        fontFamily: AppFonts.pixelChinese,
      ),
      floatingLabelStyle: TextStyle(
        color: tokens.accent,
        fontFamily: AppFonts.pixelChinese,
        fontWeight: FontWeight.w700,
      ),
      hintStyle: TextStyle(
        color: tokens.textSecondary.withValues(alpha: 0.8),
        fontFamily: AppFonts.pixelChinese,
      ),
      helperStyle: TextStyle(
        color: tokens.textSecondary,
        fontFamily: AppFonts.pixelChinese,
        fontSize: 12,
      ),
      errorStyle: TextStyle(
        color: tokens.brickRed,
        fontFamily: AppFonts.pixelChinese,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      prefixIconColor: tokens.textSecondary,
      suffixIconColor: tokens.textSecondary,
      border: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
        borderSide: BorderSide(color: tokens.cardBorder, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
        borderSide: BorderSide(color: tokens.cardBorder, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
        borderSide: BorderSide(color: tokens.accent, width: 2.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
        borderSide: BorderSide(color: tokens.brickRed, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
        borderSide: BorderSide(color: tokens.brickRed, width: 2.5),
      ),
    ),
    textTheme: base.textTheme
        .apply(
          fontFamily: AppFonts.pixelChinese,
          bodyColor: tokens.textPrimary,
          displayColor: tokens.textPrimary,
        )
        .copyWith(
          displaySmall: base.textTheme.displaySmall?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 48,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 36,
            fontWeight: FontWeight.w700,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 28,
            fontWeight: FontWeight.w700,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          titleSmall: base.textTheme.titleSmall?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 16,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 15,
          ),
          bodySmall: base.textTheme.bodySmall?.copyWith(
            color: tokens.textSecondary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 13,
          ),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            color: tokens.textPrimary,
            fontFamily: AppFonts.pixelChinese,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
    filledButtonTheme: FilledButtonThemeData(style: filledButtonStyle),
    outlinedButtonTheme: OutlinedButtonThemeData(style: outlinedButtonStyle),
    textButtonTheme: TextButtonThemeData(style: textButtonStyle),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(blockShape),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.textSecondary.withValues(alpha: 0.45);
          }
          return tokens.textPrimary;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: tokens.accent, width: 2.5);
          }
          return BorderSide.none;
        }),
        iconSize: const WidgetStatePropertyAll(22),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(AppSpacing.sm)),
        overlayColor: interactiveOverlay,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.surface,
      elevation: 12,
      shadowColor: tokens.hardShadow.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.xl)),
        side: BorderSide(color: tokens.cardBorder, width: 2),
      ),
      titleTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontFamily: AppFonts.pixelChinese,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontFamily: AppFonts.pixelChinese,
        fontSize: 15,
        height: 1.5,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: tokens.surface.withValues(alpha: 0.94),
      selectedColor: tokens.accent,
      secondarySelectedColor: tokens.accent,
      disabledColor: tokens.surfaceVariant.withValues(alpha: 0.5),
      checkmarkColor: Colors.white,
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: tokens.brickYellow, width: 2.5);
        }
        if (states.contains(WidgetState.selected)) {
          return BorderSide(color: tokens.accent, width: 1.5);
        }
        return BorderSide(color: tokens.cardBorder, width: 1.5);
      }),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
      ),
      labelStyle: TextStyle(
        fontFamily: AppFonts.pixelChinese,
        fontWeight: FontWeight.w700,
        fontSize: 14,
        color: tokens.textPrimary,
      ),
      secondaryLabelStyle: const TextStyle(
        fontFamily: AppFonts.pixelChinese,
        fontWeight: FontWeight.w700,
        fontSize: 14,
        color: Colors.white,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: isDark
          ? tokens.surfaceVariant
          : const Color(0xFF1E2D42),
      contentTextStyle: const TextStyle(
        fontFamily: AppFonts.pixelChinese,
        color: Colors.white,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
      actionTextColor: tokens.brickYellow,
      elevation: 10,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
        side: BorderSide(
          color: tokens.accent.withValues(alpha: 0.65),
          width: 1.5,
        ),
      ),
      behavior: SnackBarBehavior.floating,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: tokens.surface,
      elevation: 10,
      shadowColor: tokens.hardShadow.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
        side: BorderSide(color: tokens.cardBorder, width: 1.5),
      ),
      textStyle: TextStyle(
        fontFamily: AppFonts.pixelChinese,
        color: tokens.textPrimary,
        fontWeight: FontWeight.w700,
        fontSize: 14,
      ),
    ),
    dividerColor: tokens.cardBorder.withValues(alpha: 0.65),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.white;
        }
        return tokens.textSecondary;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return tokens.accent;
        }
        return tokens.surfaceVariant;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.transparent;
        }
        return tokens.cardBorder;
      }),
    ),
  );
}
