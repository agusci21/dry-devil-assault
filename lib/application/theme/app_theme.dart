import 'package:flutter/material.dart';

/// Color palette of the kiosk design system (dark, high-contrast).
abstract final class AppColors {
  static const Color background = Color(0xFF0B0E14);
  static const Color surface = Color(0xFF141A24);
  static const Color surfaceAlt = Color(0xFF1C2433);
  static const Color border = Color(0xFF2A3547);
  static const Color primary = Color(0xFF3DDC97);
  static const Color onPrimary = Color(0xFF06130D);
  static const Color textPrimary = Color(0xFFE6EDF3);
  static const Color textSecondary = Color(0xFF8B98A9);
  static const Color success = Color(0xFF2ECC71);
  static const Color warning = Color(0xFFF1C40F);
  static const Color danger = Color(0xFFE74C3C);
  static const Color info = Color(0xFF6BCBFF);
  static const Color onDanger = Color(0xFFFFFFFF);

  /// Transportes de confianza: HTTP en verde y Bluetooth en azul.
  static const Color trustHttp = Color(0xFF2ECC71);
  static const Color trustBluetooth = Color(0xFF4C9AFF);
}

/// Spacing scale.
abstract final class DdSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

/// Responsive breakpoints for the kiosk UI.
///
/// The primary target is the 3.5" LCD (480x320 logical pixels). Below these
/// thresholds the design system switches to a denser typography and layout.
abstract final class DdLayout {
  static const double compactWidth = 400;
  static const double compactHeight = 520;

  /// Whether the available surface is too small for the regular kiosk layout.
  static bool isCompact(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width < compactWidth || size.height < compactHeight;
  }
}

/// Text styles used by [DdText].
abstract final class DdTextStyles {
  static const TextStyle title = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  static const TextStyle heading = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );
  static const TextStyle body = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );
  static const TextStyle label = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.3,
  );
  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.3,
  );
  static const TextStyle mono = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.4,
    fontFamily: 'monospace',
  );

  // Compact variants used on the 480x320 LCD.
  static const TextStyle compactTitle = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  static const TextStyle compactHeading = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );
  static const TextStyle compactBody = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.3,
  );
  static const TextStyle compactLabel = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.25,
  );
  static const TextStyle compactCaption = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w400,
    height: 1.25,
  );
  static const TextStyle compactMono = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.3,
    fontFamily: 'monospace',
  );
}

/// Builds the application [ThemeData].
abstract final class AppTheme {
  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primary,
        onPrimary: AppColors.onPrimary,
        secondary: AppColors.textSecondary,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        error: AppColors.danger,
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
      ),
    );
  }
}
