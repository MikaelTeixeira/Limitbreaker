import 'package:flutter/material.dart';

/// Paleta Limit Breaker: arena escura com dourado como único acento.
abstract final class AppColors {
  static const voidBlack = Color(0xFF080808);
  static const carbon = Color(0xFF121212);
  static const graphite = Color(0xFF242424);
  static const ash = Color(0xFF1A1A1A);
  static const steel = Color(0xFFA3A39B);
  static const controlOutline = Color(0xFF77776F);
  static const bone = Color(0xFFF4F1E8);
  static const gold = Color(0xFFD4AF37);
  static const goldDeep = Color(0xFF8A6D1B);
  static const danger = Color(0xFFFF7A7F);
  static const cool = Color(0xFF7FB2E5);

  /// Nome histórico do acento; hoje é o dourado da marca.
  static const frost = gold;
}

abstract final class AppSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

abstract final class AppRadius {
  static const sm = 8.0;
  static const md = 14.0;
  static const lg = 22.0;
}

abstract final class AppFonts {
  static const display = 'BarlowCondensed';
  static const body = 'Barlow';
}

abstract final class AppTheme {
  static ThemeData get dark {
    const scheme = ColorScheme.dark(
      surface: AppColors.carbon,
      surfaceContainerHighest: AppColors.graphite,
      primary: AppColors.gold,
      onPrimary: AppColors.voidBlack,
      secondary: AppColors.bone,
      onSecondary: AppColors.voidBlack,
      tertiary: AppColors.cool,
      error: AppColors.danger,
      onError: AppColors.voidBlack,
      onSurface: AppColors.bone,
      outline: AppColors.controlOutline,
    );
    final radius = BorderRadius.circular(AppRadius.md);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm + 2),
          borderSide: BorderSide(color: color, width: width),
        );
    const buttonText = TextStyle(
      fontFamily: AppFonts.display,
      fontWeight: FontWeight.w800,
      fontSize: 17,
      letterSpacing: .8,
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.sm + 2),
    );
    return ThemeData(
      useMaterial3: true,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      focusColor: AppColors.gold.withValues(alpha: .35),
      hoverColor: AppColors.gold.withValues(alpha: .12),
      highlightColor: AppColors.gold.withValues(alpha: .20),
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.voidBlack,
      colorScheme: scheme,
      fontFamily: AppFonts.body,
      dividerColor: AppColors.graphite,
      dividerTheme: const DividerThemeData(
        color: AppColors.graphite,
        space: 1,
        thickness: 1,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.gold,
        selectionColor: AppColors.gold.withValues(alpha: .35),
        selectionHandleColor: AppColors.gold,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.gold,
        circularTrackColor: AppColors.graphite,
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontFamily: AppFonts.display,
          fontSize: 64,
          fontWeight: FontWeight.w800,
          height: .92,
          letterSpacing: -.5,
        ),
        displayMedium: TextStyle(
          fontFamily: AppFonts.display,
          fontSize: 44,
          fontWeight: FontWeight.w800,
          height: .96,
          letterSpacing: -.3,
        ),
        headlineMedium: TextStyle(
          fontFamily: AppFonts.display,
          fontSize: 28,
          fontWeight: FontWeight.w800,
          height: 1,
          letterSpacing: .2,
        ),
        titleLarge: TextStyle(
          fontFamily: AppFonts.display,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          height: 1.05,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: .1,
        ),
        bodyLarge: TextStyle(fontSize: 17, height: 1.45),
        bodyMedium: TextStyle(
          fontSize: 15,
          height: 1.4,
          color: Color(0xFFBDBDB4),
        ),
        labelLarge: TextStyle(
          fontFamily: AppFonts.display,
          fontSize: 17,
          fontWeight: FontWeight.w800,
          letterSpacing: .8,
        ),
        labelSmall: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.1,
          color: AppColors.steel,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.voidBlack,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: AppFonts.display,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.4,
          color: AppColors.bone,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.carbon,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AppColors.graphite),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.steel,
        minVerticalPadding: 10,
        shape: RoundedRectangleBorder(borderRadius: radius),
        titleTextStyle: const TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.bone,
        ),
        subtitleTextStyle: const TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 14,
          height: 1.35,
          color: AppColors.steel,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.ash,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        floatingLabelStyle: const TextStyle(color: AppColors.gold),
        labelStyle: const TextStyle(color: AppColors.steel),
        helperStyle: const TextStyle(color: AppColors.steel, fontSize: 13),
        border: border(AppColors.controlOutline),
        enabledBorder: border(AppColors.controlOutline),
        disabledBorder: border(AppColors.ash),
        focusedBorder: border(AppColors.gold, 2),
        errorBorder: border(AppColors.danger),
        focusedErrorBorder: border(AppColors.danger, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.voidBlack,
              disabledBackgroundColor: AppColors.graphite,
              disabledForegroundColor: const Color(0xFF77776F),
              shape: buttonShape,
              textStyle: buttonText,
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? const BorderSide(color: AppColors.bone, width: 2)
                    : BorderSide.none,
              ),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 54),
          foregroundColor: AppColors.bone,
          side: const BorderSide(color: AppColors.goldDeep, width: 1.5),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: AppColors.gold,
              shape: buttonShape,
              textStyle: buttonText.copyWith(fontSize: 16),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? const BorderSide(color: AppColors.gold, width: 2)
                    : BorderSide.none,
              ),
            ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.voidBlack,
        extendedTextStyle: buttonText,
        shape: buttonShape,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: AppColors.bone,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.ash,
        selectedColor: AppColors.gold,
        side: const BorderSide(color: AppColors.controlOutline),
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          color: AppColors.bone,
        ),
        secondaryLabelStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          color: AppColors.voidBlack,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: AppFonts.display,
              fontWeight: FontWeight.w800,
              fontSize: 16,
              letterSpacing: 1,
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.gold
                : AppColors.ash,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.voidBlack
                : AppColors.bone,
          ),
          side: const WidgetStatePropertyAll(
            BorderSide(color: AppColors.controlOutline),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0D0D0D),
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.gold,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? AppColors.voidBlack
                : AppColors.steel,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: .4,
            color: states.contains(WidgetState.selected)
                ? AppColors.voidBlack
                : AppColors.steel,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xFF171717),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: const BorderSide(color: AppColors.graphite),
        ),
        titleTextStyle: const TextStyle(
          fontFamily: AppFonts.display,
          fontSize: 26,
          fontWeight: FontWeight.w800,
          color: AppColors.bone,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF171717),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.lg),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.bone,
        contentTextStyle: const TextStyle(
          color: AppColors.voidBlack,
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.voidBlack
              : AppColors.steel,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.gold
              : AppColors.controlOutline,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: const Color(0xFF1B1B1B),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AppColors.graphite),
        ),
      ),
    );
  }
}
