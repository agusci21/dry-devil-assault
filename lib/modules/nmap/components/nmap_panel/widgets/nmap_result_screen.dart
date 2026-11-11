import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_host_detail_view.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_host_list_view.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_topology_view.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

export 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart'
    show NmapResultPane;

/// Results pane used by both the live scan and the saved history.
///
/// It is a dedicated screen: a compact top bar plus a full-height host list or
/// topology map. On wide screens the list/map and the selected host details are
/// shown side by side.
final class NmapResultScreen extends StatefulWidget {
  const NmapResultScreen({
    super.key,
    required this.report,
    required this.title,
    required this.onBack,
    this.subtitle,
    this.warning,
    this.saved = false,
    this.initialPane = NmapResultPane.list,
    this.pane,
    this.onPaneChanged,
    this.showTopBar = true,
    this.onRescanHost,
    this.onRunSuggestion,
    this.onAuditVulnerabilities,
    this.selectedIndex,
    this.onSelectedIndexChanged,
    this.detailOpen,
    this.onDetailOpenChanged,
  });

  final NmapScanReport report;
  final String title;
  final VoidCallback onBack;
  final String? subtitle;
  final String? warning;
  final bool saved;
  final NmapResultPane initialPane;

  /// Optional externally controlled pane. When provided, the screen does not
  /// keep its own pane state.
  final NmapResultPane? pane;
  final ValueChanged<NmapResultPane>? onPaneChanged;

  /// Live scans dock the controls in the app bar and hide the internal bar.
  final bool showTopBar;
  final ValueChanged<NmapHost>? onRescanHost;
  final ValueChanged<NmapScanConfig>? onRunSuggestion;
  final ValueChanged<NmapHost>? onAuditVulnerabilities;

  /// Optional externally controlled selection (live scan app bar).
  final int? selectedIndex;
  final ValueChanged<int>? onSelectedIndexChanged;

  /// Optional externally controlled compact detail flag (live scan app bar).
  final bool? detailOpen;
  final ValueChanged<bool>? onDetailOpenChanged;

  @override
  State<NmapResultScreen> createState() => _NmapResultScreenState();
}

class _NmapResultScreenState extends State<NmapResultScreen> {
  late NmapResultPane _localPane = widget.initialPane;
  int _localSelectedIndex = 0;
  bool _localDetailOpen = false;

  NmapResultPane get _pane => widget.pane ?? _localPane;

  List<NmapHost> get _hosts => widget.report.visibleHosts;

  int get _safeIndex {
    final length = _hosts.length;
    if (length == 0) return 0;
    final source = widget.selectedIndex ?? _localSelectedIndex;
    if (source < 0) return 0;
    if (source >= length) return length - 1;
    return source;
  }

  bool get _detailOpen => widget.detailOpen ?? _localDetailOpen;

  NmapHost? get _selected => _hosts.isEmpty ? null : _hosts[_safeIndex];

  @override
  void didUpdateWidget(covariant NmapResultScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report != widget.report) {
      _localSelectedIndex = _safeIndex;
    }
    if (oldWidget.pane != widget.pane) {
      _localDetailOpen = false;
    }
  }

  void _select(int index) {
    _selectIndex(index);
    if (DdLayout.isCompact(context)) _setDetailOpen(true);
  }

  void _selectIndex(int index) {
    final length = _hosts.length;
    if (length == 0) return;
    final safe = index.clamp(0, length - 1).toInt();
    if (widget.onSelectedIndexChanged != null) {
      widget.onSelectedIndexChanged!(safe);
    } else {
      setState(() => _localSelectedIndex = safe);
    }
  }

  void _previous() {
    final length = _hosts.length;
    if (length == 0) return;
    _select((_safeIndex - 1 + length) % length);
  }

  void _next() {
    final length = _hosts.length;
    if (length == 0) return;
    _select((_safeIndex + 1) % length);
  }

  void _setDetailOpen(bool open) {
    if (widget.onDetailOpenChanged != null) {
      widget.onDetailOpenChanged!(open);
    } else {
      setState(() => _localDetailOpen = open);
    }
  }

  void _closeDetail() => _setDetailOpen(false);

  void _setPane(NmapResultPane pane) {
    if (widget.onPaneChanged != null) {
      widget.onPaneChanged!(pane);
    } else {
      setState(() => _localPane = pane);
    }
    _setDetailOpen(false);
  }

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final hosts = _hosts;

    if (compact && _detailOpen && _selected != null) {
      return NmapHostDetailView(
        key: ValueKey('nmap-host-detail-${_selected!.address}'),
        host: _selected!,
        index: _safeIndex,
        total: hosts.length,
        onBack: _closeDetail,
        onPrevious: _previous,
        onNext: _next,
        showHeader: widget.showTopBar,
        onRescanHost: widget.onRescanHost,
        onRunSuggestion: widget.onRunSuggestion,
        onAuditVulnerabilities: widget.onAuditVulnerabilities,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showTopBar)
          _TopBar(
            title: widget.title,
            subtitle: _subtitleFor(hosts.length),
            onBack: widget.onBack,
            pane: _pane,
            onPaneChanged: _setPane,
            saved: widget.saved,
          ),
        if (widget.warning != null)
          Padding(
            padding: const EdgeInsets.only(top: DdSpacing.sm),
            child: DdAlert(message: widget.warning!),
          ),
        const SizedBox(height: DdSpacing.sm),
        Expanded(
          child: hosts.isEmpty
              ? const Center(
                  child: DdText(
                    'Sin hosts detectados.',
                    variant: DdTextVariant.body,
                    color: AppColors.textSecondary,
                  ),
                )
              : compact
              ? _compactBody()
              : _wideBody(hosts),
        ),
      ],
    );
  }

  String _subtitleFor(int hostCount) {
    final parts = <String>[
      if (widget.subtitle != null) widget.subtitle!,
      '$hostCount ${hostCount == 1 ? 'host' : 'hosts'}',
      '${widget.report.openPortCount} puertos abiertos',
    ];
    return parts.join(' · ');
  }

  Widget _compactBody() {
    return switch (_pane) {
      NmapResultPane.list => NmapHostListView(
        report: widget.report,
        showSummary: false,
        selectedIndex: _safeIndex,
        onSelected: _select,
      ),
      NmapResultPane.topology => NmapTopologyView(
        report: widget.report,
        selectedIndex: _safeIndex,
        onSelect: _selectIndex,
        onOpen: _select,
      ),
    };
  }

  Widget _wideBody(List<NmapHost> hosts) {
    final list = NmapHostListView(
      report: widget.report,
      showSummary: false,
      selectedIndex: _safeIndex,
      onSelected: _select,
    );
    final map = NmapTopologyView(
      report: widget.report,
      selectedIndex: _safeIndex,
      onSelect: _selectIndex,
      onOpen: _select,
    );
    final detail = NmapHostDetailView(
      key: ValueKey('nmap-host-detail-${_selected!.address}'),
      host: _selected!,
      index: _safeIndex,
      total: hosts.length,
      showBackButton: false,
      showHeader: false,
      onBack: _closeDetail,
      onPrevious: _previous,
      onNext: _next,
      onRescanHost: widget.onRescanHost,
      onRunSuggestion: widget.onRunSuggestion,
      onAuditVulnerabilities: widget.onAuditVulnerabilities,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: _pane == NmapResultPane.list ? 2 : 3,
          child: _pane == NmapResultPane.list ? list : map,
        ),
        const SizedBox(width: DdSpacing.md),
        Expanded(flex: _pane == NmapResultPane.list ? 3 : 2, child: detail),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.subtitle,
    required this.onBack,
    required this.pane,
    required this.onPaneChanged,
    required this.saved,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;
  final NmapResultPane pane;
  final ValueChanged<NmapResultPane> onPaneChanged;
  final bool saved;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        DdIconButton(icon: Icons.arrow_back, size: 40, onPressed: onBack),
        const SizedBox(width: DdSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              DdText(
                title,
                variant: DdTextVariant.body,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              DdText(
                subtitle,
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        if (saved) ...[
          const SizedBox(width: DdSpacing.xs),
          Semantics(
            label: 'Guardado en el historial',
            child: const Icon(
              Icons.cloud_done_outlined,
              color: AppColors.success,
              size: 20,
            ),
          ),
        ],
        const SizedBox(width: DdSpacing.xs),
        DdIconButton(
          icon: Icons.view_list,
          size: 40,
          selected: pane == NmapResultPane.list,
          onPressed: () => onPaneChanged(NmapResultPane.list),
        ),
        const SizedBox(width: DdSpacing.xs),
        DdIconButton(
          icon: Icons.hub_outlined,
          size: 40,
          selected: pane == NmapResultPane.topology,
          onPressed: () => onPaneChanged(NmapResultPane.topology),
        ),
      ],
    );
  }
}
