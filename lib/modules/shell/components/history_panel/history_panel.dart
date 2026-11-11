import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/handshake_history_panel.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/nmap_history_panel.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Feature whose history is currently selected.
enum HistoryFeature { networkScans, handshakes }

/// Global history with an explicit selector per implemented service.
///
/// The user can always tell which service's captures are being listed; the
/// selection is never inferred from the last capture.
final class HistoryPanel extends StatefulWidget {
  const HistoryPanel({
    super.key,
    this.initialFeature = HistoryFeature.networkScans,
    this.onRescanHost,
    this.onRunSuggestion,
    this.onAuditVulnerabilities,
    this.onDetailChanged,
  });

  final HistoryFeature initialFeature;
  final ValueChanged<NmapHost>? onRescanHost;
  final ValueChanged<NmapScanConfig>? onRunSuggestion;
  final ValueChanged<NmapHost>? onAuditVulnerabilities;
  final ValueChanged<bool>? onDetailChanged;

  @override
  State<HistoryPanel> createState() => _HistoryPanelState();
}

class _HistoryPanelState extends State<HistoryPanel> {
  late HistoryFeature _selected = widget.initialFeature;

  @override
  void didUpdateWidget(covariant HistoryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFeature != widget.initialFeature) {
      setState(() => _selected = widget.initialFeature);
      widget.onDetailChanged?.call(false);
    }
  }

  void _select(HistoryFeature feature) {
    if (_selected == feature) return;
    setState(() => _selected = feature);
    widget.onDetailChanged?.call(false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DdButton(
                label: 'Escaneos',
                icon: Icons.radar,
                dense: true,
                selected: _selected == HistoryFeature.networkScans,
                onPressed: () => _select(HistoryFeature.networkScans),
              ),
            ),
            const SizedBox(width: DdSpacing.sm),
            Expanded(
              child: DdButton(
                label: 'Handshakes',
                icon: Icons.wifi_lock,
                dense: true,
                selected: _selected == HistoryFeature.handshakes,
                onPressed: () => _select(HistoryFeature.handshakes),
              ),
            ),
          ],
        ),
        const SizedBox(height: DdSpacing.sm),
        Expanded(
          child: switch (_selected) {
            HistoryFeature.networkScans => NmapHistoryPanel(
              onRescanHost: widget.onRescanHost,
              onRunSuggestion: widget.onRunSuggestion,
              onAuditVulnerabilities: widget.onAuditVulnerabilities,
              onDetailChanged: widget.onDetailChanged,
            ),
            HistoryFeature.handshakes => HandshakeHistoryPanel(
              onDetailChanged: widget.onDetailChanged,
            ),
          },
        ),
      ],
    );
  }
}
