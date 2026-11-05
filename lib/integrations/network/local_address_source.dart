import 'dart:io';

import 'package:dry_devil/integrations/network/i_local_address_source.dart';

/// [ILocalAddressSource] over the host network interfaces.
///
/// Returns the first routable IPv4 address in interface priority order:
/// wireless (`wlan0`/`wlp*`) → wired (`eth0`/`en*`) → other → USB gadget.
/// That keeps the QR on the WiFi/LAN address when the USB gadget is also up,
/// and still yields `10.42.0.1` when the field hotspot is the only network.
/// Link-local (`169.254.x.x`) addresses are skipped when a routable one exists.
/// Never throws: a failure simply yields `null`.
final class LocalAddressSource implements ILocalAddressSource {
  LocalAddressSource({Future<List<String>> Function()? addressLister})
    : _addressLister = addressLister ?? _listSystemAddresses;

  /// Address assigned to the Pi on the private field network.
  static const String fieldHost = '10.42.0.1';

  static const String _linkLocalPrefix = '169.254.';

  final Future<List<String>> Function() _addressLister;

  @override
  Future<String?> primaryAddress() async {
    try {
      final addresses = await _addressLister();
      for (final address in addresses) {
        if (!address.startsWith(_linkLocalPrefix)) return address;
      }
      return addresses.isEmpty ? null : addresses.first;
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>> _listSystemAddresses() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    interfaces.sort(
      (first, second) =>
          _priority(first.name).compareTo(_priority(second.name)),
    );
    return <String>[
      for (final interface in interfaces)
        for (final address in interface.addresses) address.address,
    ];
  }

  /// Lower values win: WiFi before Ethernet before the USB gadget.
  static int _priority(String interfaceName) {
    if (interfaceName == 'wlan0' || interfaceName.startsWith('wlp')) return 0;
    if (interfaceName == 'eth0' || interfaceName.startsWith('en')) return 1;
    if (interfaceName.startsWith('usb')) return 3;
    return 2;
  }
}
