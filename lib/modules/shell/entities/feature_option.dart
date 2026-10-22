import 'package:flutter/material.dart';

/// Feature entries shown in the left navigation panel.
///
/// `home`, `networkScan` (Nmap), `handshakeCapture` (hcxtools) and `history`
/// (selector per service) are implemented today. The other entries are
/// "potential options": selecting them renders a `ComingSoon` placeholder
/// until a module implements and routes them.
enum FeatureOption {
  home(label: 'Inicio', icon: Icons.home_outlined),
  networkScan(label: 'Escaneo de redes', icon: Icons.radar),
  history(label: 'Historial', icon: Icons.history),
  vulnerabilityScan(label: 'Vulnerabilidades', icon: Icons.security),
  handshakeCapture(label: 'Captura de handshakes', icon: Icons.wifi_lock),
  hashcat(label: 'Hashcat', icon: Icons.password),
  settings(label: 'Ajustes', icon: Icons.settings_outlined);

  const FeatureOption({required this.label, required this.icon});

  final String label;
  final IconData icon;
}
