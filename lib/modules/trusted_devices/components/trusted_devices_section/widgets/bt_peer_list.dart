// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/trusted_devices/entities/bt_peer.dart';

/// Lista de pares Bluetooth detectados por BlueZ.
///
/// No incluye scroll propio: Ajustes ya envuelve la sección en `DdScrollArea`.
/// Un solo dueño del scroll evita anidar gestos y mantiene la lista plana en
/// la LCD de 480x320.
final class BtPeerList extends StatelessWidget {
  const BtPeerList({
    super.key,
    required this.peers,
    required this.selectedAddress,
    required this.onSelect,
  });

  final List<BtPeer> peers;
  final String selectedAddress;
  final ValueChanged<BtPeer> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < peers.length; index++) ...[
          if (index > 0) const SizedBox(height: DdSpacing.xs),
          DdButton(
            label: _label(peers[index]),
            icon: peers[index].connected
                ? Icons.bluetooth_connected
                : Icons.bluetooth,
            selected: peers[index].address == selectedAddress,
            dense: true,
            onPressed: () => onSelect(peers[index]),
          ),
        ],
      ],
    );
  }

  static String _label(BtPeer peer) {
    final status = peer.connected
        ? 'conectado'
        : peer.paired
        ? 'emparejado'
        : 'disponible';
    return '${peer.displayName} · ${peer.address} · $status';
  }
}
