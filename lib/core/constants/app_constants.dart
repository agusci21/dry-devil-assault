/// Application-wide constants.
abstract final class AppConstants {
  static const String appName = 'Dry Devil';

  /// Minimum touch target size, in logical pixels. Keeps every interactive
  /// control comfortably tappable on a 3.5" screen.
  static const double minTouchTarget = 48;

  /// Large control size used by the primary navigation and action buttons.
  static const double largeControlSize = 56;

  /// Left feature panel width when expanded, in logical pixels.
  static const double sidePanelWidth = 260;

  /// Left feature panel width on compact screens (480x320 LCD).
  static const double compactSidePanelWidth = 240;

  /// Directorio predeterminado del log persistente.
  static const String defaultLogDirectory = '/var/log/dry_devil';
}
