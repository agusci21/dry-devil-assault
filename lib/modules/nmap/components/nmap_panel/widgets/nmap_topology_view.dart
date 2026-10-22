import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_topology_layout.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';

/// Radial host map with compass navigation.
///
/// The host list is the primary navigation, but the map gives a quick spatial
/// overview on the tiny LCD. The compass row is always button-operated.
final class NmapTopologyView extends StatelessWidget {
  const NmapTopologyView({
    super.key,
    required this.report,
    required this.selectedIndex,
    required this.onSelect,
    required this.onOpen,
  });

  final NmapScanReport report;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final hosts = report.visibleHosts;
    if (hosts.isEmpty) {
      return const Center(
        child: DdText(
          'Sin hosts detectados.',
          variant: DdTextVariant.body,
          color: AppColors.textSecondary,
        ),
      );
    }

    final selected = _safeIndex(selectedIndex, hosts.length);
    return LayoutBuilder(
      builder: (context, constraints) {
        final mapHeight = math.max(60.0, constraints.maxHeight - 66);
        final layout = NmapTopologyLayout.create(
          size: Size(constraints.maxWidth, mapHeight),
          ringIndices: [for (final host in hosts) _ringFor(host)],
        );

        void move(Offset direction) {
          final next = NmapTopologyLayout.nearestInDirection(
            positions: layout.positions,
            from: selected,
            direction: direction,
          );
          if (next != null) onSelect(next);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: mapHeight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final index = NmapTopologyLayout.nearestTo(
                    positions: layout.positions,
                    point: details.localPosition,
                  );
                  if (index != null) onSelect(index);
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      key: const ValueKey('nmap-topology-map'),
                      painter: _TopologyPainter(
                        positions: layout.positions,
                        center: layout.center,
                        ringRadii: layout.ringRadii,
                        hosts: hosts,
                        selectedIndex: selected,
                      ),
                    ),
                    Positioned(
                      left: layout.center.dx + 10,
                      top: layout.center.dy - 8,
                      child: const DdText(
                        'Tú',
                        variant: DdTextVariant.caption,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: DdSpacing.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _CompassButton(
                  icon: Icons.west,
                  label: 'Host al oeste',
                  onPressed: () => move(const Offset(-1, 0)),
                ),
                const SizedBox(width: DdSpacing.xs),
                _CompassButton(
                  icon: Icons.north,
                  label: 'Host al norte',
                  onPressed: () => move(const Offset(0, -1)),
                ),
                const SizedBox(width: DdSpacing.xs),
                _CompassButton(
                  icon: Icons.south,
                  label: 'Host al sur',
                  onPressed: () => move(const Offset(0, 1)),
                ),
                const SizedBox(width: DdSpacing.xs),
                _CompassButton(
                  icon: Icons.east,
                  label: 'Host al este',
                  onPressed: () => move(const Offset(1, 0)),
                ),
                const SizedBox(width: DdSpacing.xs),
                _CompassButton(
                  icon: Icons.center_focus_strong,
                  label: 'Abrir host seleccionado',
                  onPressed: () => onOpen(selected),
                ),
              ],
            ),
            DdText(
              _labelFor(hosts[selected]),
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    );
  }

  int _safeIndex(int index, int length) {
    if (index < 0) return 0;
    if (index >= length) return length - 1;
    return index;
  }

  int _ringFor(NmapHost host) {
    if (host.trace.isEmpty) return 2;
    if (host.trace.length >= 3) return 2;
    return host.trace.length - 1;
  }

  String _labelFor(NmapHost host) {
    if (host.hostnames.isEmpty) return host.address;
    return '${host.address} · ${host.displayName}';
  }
}

class _CompassButton extends StatelessWidget {
  const _CompassButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: DdIconButton(icon: icon, size: 40, onPressed: onPressed),
    );
  }
}

class _TopologyPainter extends CustomPainter {
  const _TopologyPainter({
    required this.positions,
    required this.center,
    required this.ringRadii,
    required this.hosts,
    required this.selectedIndex,
  });

  final List<Offset> positions;
  final Offset center;
  final List<double> ringRadii;
  final List<NmapHost> hosts;
  final int selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final ringPaint = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final radius in ringRadii) {
      canvas.drawCircle(center, radius, ringPaint);
    }

    final edgePaint = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final position in positions) {
      canvas.drawLine(center, position, edgePaint);
    }

    canvas.drawCircle(center, 7, Paint()..color = AppColors.primary);
    canvas.drawCircle(center, 12, ringPaint);

    for (var index = 0; index < positions.length; index++) {
      final host = hosts[index];
      final selected = index == selectedIndex;
      final color = _hostColor(host.status);
      if (selected) {
        canvas.drawCircle(
          positions[index],
          10,
          Paint()
            ..color = AppColors.primary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      canvas.drawCircle(
        positions[index],
        selected ? 6 : 4,
        Paint()..color = selected ? AppColors.primary : color,
      );
    }
  }

  Color _hostColor(NmapHostStatus status) {
    return switch (status) {
      NmapHostStatus.up => AppColors.success,
      NmapHostStatus.down => AppColors.danger,
      NmapHostStatus.unknown => AppColors.textSecondary,
    };
  }

  @override
  bool shouldRepaint(covariant _TopologyPainter oldDelegate) => true;
}
