// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:equatable/equatable.dart';

/// One entry of the server-driven lateral menu (`nav`).
final class UiNavItem extends Equatable {
  const UiNavItem({
    required this.id,
    required this.label,
    required this.icon,
    this.selected = false,
  });

  /// Stable module id (`home`, `nmap`, …). It is also the target screen id.
  final String id;
  final String label;

  /// Icon name interpreted by the client. The server never sends assets.
  final String icon;

  /// Marks the module that owns the active screen.
  final bool selected;

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'icon': icon,
    'selected': selected,
  };

  @override
  List<Object?> get props => [id, label, icon, selected];
}

/// Module advertised in the lateral menu, independent of its screen.
final class UiModule extends Equatable {
  const UiModule({required this.id, required this.label, required this.icon});

  final String id;
  final String label;
  final String icon;

  Map<String, Object?> toJson() => {'id': id, 'label': label, 'icon': icon};

  @override
  List<Object?> get props => [id, label, icon];
}

/// Canonical menu order. The screen registry mirrors it: `home` and `nmap`
/// have real screens and the rest fall back to a placeholder.
const remoteUiModules = <UiModule>[
  UiModule(id: 'home', label: 'Inicio', icon: 'home'),
  UiModule(id: 'wifi', label: 'Redes WiFi', icon: 'wifi'),
  UiModule(id: 'nmap', label: 'Escaneo de redes', icon: 'radar'),
  UiModule(id: 'history', label: 'Historial', icon: 'history'),
  UiModule(id: 'vulnerabilities', label: 'Vulnerabilidades', icon: 'security'),
  UiModule(id: 'handshake', label: 'Captura de handshakes', icon: 'wifi_lock'),
  UiModule(id: 'hashcat', label: 'Hashcat', icon: 'password'),
  UiModule(id: 'sharing', label: 'Compartir', icon: 'share'),
  UiModule(
    id: 'trusted_devices',
    label: 'Dispositivos de confianza',
    icon: 'verified_user',
  ),
  UiModule(id: 'bettercap', label: 'Bettercap', icon: 'bolt'),
  UiModule(id: 'router_audit', label: 'Auditoría de router', icon: 'router'),
  UiModule(id: 'dos', label: 'DoS', icon: 'speed'),
  UiModule(id: 'settings', label: 'Ajustes', icon: 'settings'),
];
