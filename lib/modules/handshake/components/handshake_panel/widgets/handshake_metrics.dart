import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_metric_dial.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_stats.dart';

/// Row of four live counters: APs, clients, EAPOL and PMKID.
final class HandshakeMetrics extends StatelessWidget {
  const HandshakeMetrics({super.key, required this.stats});

  final HandshakeStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DdMetricDial(
            value: stats.accessPoints,
            label: 'APs',
            icon: Icons.router_outlined,
            color: AppColors.info,
          ),
        ),
        Expanded(
          child: DdMetricDial(
            value: stats.clients,
            label: 'Clientes',
            icon: Icons.devices_other,
          ),
        ),
        Expanded(
          child: DdMetricDial(
            value: stats.eapol,
            label: 'EAPOL',
            icon: Icons.swap_horiz,
            color: AppColors.warning,
          ),
        ),
        Expanded(
          child: DdMetricDial(
            value: stats.pmkid,
            label: 'PMKID',
            icon: Icons.vpn_key_outlined,
            color: stats.pmkid > 0 ? AppColors.success : AppColors.primary,
          ),
        ),
      ],
    );
  }
}
