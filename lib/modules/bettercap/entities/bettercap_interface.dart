import 'package:equatable/equatable.dart';

/// Interfaz de red disponible para el motor Bettercap.
final class BettercapInterface extends Equatable {
  const BettercapInterface({
    required this.name,
    required this.ipv4,
    required this.prefixLength,
    required this.mac,
    this.isWireless = false,
    this.isMonitor = false,
    this.isDefault = false,
  });

  /// Nombre del dispositivo, por ejemplo `eth0` o `wlan0`.
  final String name;

  /// Dirección IPv4 de la interfaz.
  final String ipv4;

  /// Longitud de prefijo CIDR (`0..32`).
  final int prefixLength;

  /// MAC de la interfaz.
  final String mac;

  /// La interfaz es inalámbrica.
  final bool isWireless;

  /// La interfaz está en modo monitor.
  final bool isMonitor;

  /// Es la interfaz de salida por defecto.
  final bool isDefault;

  /// Representación CIDR, por ejemplo `192.168.1.10/24`.
  String get cidr => '$ipv4/$prefixLength';

  /// La interfaz parece virtual (docker, bridge, VPN, contenedores…).
  ///
  /// Se detecta por prefijo de nombre para no depender de herramientas del
  /// sistema. `br0` no se considera virtual: solo los bridges `br-`.
  bool get isVirtual {
    final lower = name.toLowerCase();
    for (final prefix in _virtualPrefixes) {
      if (lower.startsWith(prefix)) return true;
    }
    return false;
  }

  static const List<String> _virtualPrefixes = <String>[
    'docker',
    'br-',
    'veth',
    'virbr',
    'tun',
    'tap',
    'wg',
    'zt',
    'tailscale',
    'lxc',
    'cni',
    'flannel',
    'podman',
    'vxlan',
    'dummy',
  ];

  BettercapInterface copyWith({
    String? name,
    String? ipv4,
    int? prefixLength,
    String? mac,
    bool? isWireless,
    bool? isMonitor,
    bool? isDefault,
  }) {
    return BettercapInterface(
      name: name ?? this.name,
      ipv4: ipv4 ?? this.ipv4,
      prefixLength: prefixLength ?? this.prefixLength,
      mac: mac ?? this.mac,
      isWireless: isWireless ?? this.isWireless,
      isMonitor: isMonitor ?? this.isMonitor,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  @override
  List<Object?> get props => [
    name,
    ipv4,
    prefixLength,
    mac,
    isWireless,
    isMonitor,
    isDefault,
  ];
}
