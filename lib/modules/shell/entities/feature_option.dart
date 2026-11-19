import 'package:flutter/material.dart';

/// Entradas de feature que muestra el panel de navegación lateral.
///
/// `home`, `networkScan` (Nmap), `history` (selector por servicio),
/// `handshakeCapture` (hcxtools), `hashcat`, `sharing`, `bettercap`,
/// `routerAudit` y `dos` (L4 y L7: hping3/nping, siege/slowhttptest) están
/// implementados. La red WiFi
/// propia no es una opción del sidebar: vive en Ajustes → Control remoto.
/// El resto son "opciones potenciales": al seleccionarlas se renderiza un
/// marcador `ComingSoon` hasta que un módulo las implemente y las enrute.
enum FeatureOption {
  home(label: 'Inicio', icon: Icons.home_outlined),
  networkScan(label: 'Escaneo de redes', icon: Icons.radar),
  history(label: 'Historial', icon: Icons.history),
  vulnerabilityScan(label: 'Vulnerabilidades', icon: Icons.security),
  handshakeCapture(label: 'Captura de handshakes', icon: Icons.wifi_lock),
  hashcat(label: 'Hashcat', icon: Icons.password),
  sharing(label: 'Compartir', icon: Icons.ios_share),
  bettercap(label: 'Bettercap', icon: Icons.bolt),
  routerAudit(label: 'Auditoría de router', icon: Icons.router_outlined),
  dos(label: 'DoS', icon: Icons.speed),
  settings(label: 'Ajustes', icon: Icons.settings_outlined);

  const FeatureOption({required this.label, required this.icon});

  final String label;
  final IconData icon;
}
