// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/modules/remote_ui/entities/ui_navigation.dart';
import 'package:dry_devil/modules/remote_ui/screens/bettercap_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/dos_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/handshake_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/history_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/home_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/nmap_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/placeholder_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/settings_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/sharing_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/trusted_devices_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/wifi_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// Maps stable screen ids to their server-side definitions.
final class UiScreenRegistry {
  UiScreenRegistry(List<IUiScreenDefinition> screens)
    : _screens = {for (final screen in screens) screen.id: screen};

  /// Production registry: the real screens that exist plus one placeholder per
  /// remaining module of the server-driven menu.
  factory UiScreenRegistry.remoteUi({
    required NmapUiScreen nmap,
    required HistoryUiScreen history,
    required HandshakeUiScreen handshake,
    required BettercapUiScreen bettercap,
    required DosUiScreen dos,
    required SettingsUiScreen settings,
    SharingUiScreen? sharing,
    WifiUiScreen? wifi,
    TrustedDevicesUiScreen? trustedDevices,
  }) {
    final implemented = <String, IUiScreenDefinition>{
      nmap.id: nmap,
      history.id: history,
      handshake.id: handshake,
      bettercap.id: bettercap,
      dos.id: dos,
      settings.id: settings,
    };
    if (sharing != null) implemented[sharing.id] = sharing;
    if (wifi != null) implemented[wifi.id] = wifi;
    if (trustedDevices != null) {
      implemented[trustedDevices.id] = trustedDevices;
    }

    return UiScreenRegistry([
      HomeUiScreen(),
      for (final module in remoteUiModules)
        if (module.id != 'home')
          implemented[module.id] ??
              PlaceholderUiScreen(id: module.id, title: module.label),
    ]);
  }

  final Map<String, IUiScreenDefinition> _screens;

  IUiScreenDefinition? find(String id) => _screens[id];

  List<IUiScreenDefinition> get screens => List.unmodifiable(_screens.values);

  List<Map<String, Object?>> catalog() => [
    for (final screen in _screens.values)
      {'id': screen.id, 'title': screen.title},
  ];
}
