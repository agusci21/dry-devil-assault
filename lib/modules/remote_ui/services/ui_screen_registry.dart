// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/modules/remote_ui/entities/ui_navigation.dart';
import 'package:dry_devil/modules/remote_ui/screens/home_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/nmap_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/placeholder_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// Maps stable screen ids to their server-side definitions.
final class UiScreenRegistry {
  UiScreenRegistry(List<IUiScreenDefinition> screens)
    : _screens = {for (final screen in screens) screen.id: screen};

  /// Production registry: Home, Nmap and one placeholder per remaining module
  /// of the server-driven menu.
  factory UiScreenRegistry.remoteUi({required NmapUiScreen nmap}) {
    return UiScreenRegistry([
      HomeUiScreen(),
      nmap,
      for (final module in remoteUiModules)
        if (module.id != 'home' && module.id != 'nmap')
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
