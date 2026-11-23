import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scaffold.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_speed_dial.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/bettercap_panel.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/router_audit_panel.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_cubit.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_state.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/dos_panel.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/handshake_panel.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_metrics.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/hashcat_panel.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_thermal_policy.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_panel_view.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';
import 'package:dry_devil/modules/home/components/home_panel/home_panel.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/nmap_panel.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_cubit.dart';
import 'package:dry_devil/modules/power/components/power_dial/power_dial.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_cubit.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_state.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/settings_panel.dart';
import 'package:dry_devil/modules/sharing/components/sharing_panel/cubit/sharing_cubit.dart';
import 'package:dry_devil/modules/sharing/components/sharing_panel/sharing_panel.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_state.dart';
import 'package:dry_devil/modules/shell/components/history_panel/history_panel.dart';
import 'package:dry_devil/modules/shell/entities/feature_option.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_cubit.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_state.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/incoming_pairing_dialog.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/trust_event_banner.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_cubit.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_state.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/vulnerabilities_panel.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_seed.dart';
import 'package:dry_devil/modules/vulnerabilities/services/host_seed/vuln_scan_seed_mapper.dart';

/// App shell: fullscreen layout with an overlay feature panel and a content
/// area.
///
/// The panel floats over the content instead of shrinking it, so closing it
/// leaves the full width available (critical on the 480x320 LCD). Lists are
/// navigated with on-screen buttons: never with a scroll view.
final class AppShell extends StatefulWidget {
  const AppShell({super.key, this.cubit, this.powerCubit});

  final AppShellCubit? cubit;

  /// Optional power cubit for the header dial. Tests inject a fake so the real
  /// PowerService (which runs `systemctl`) is never instantiated.
  final PowerCubit? powerCubit;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final AppShellCubit _cubit =
      widget.cubit ?? IoCManager.get<AppShellCubit>();
  final ValueNotifier<bool> _speedDialOpen = ValueNotifier<bool>(false);
  NmapCubit? _nmapCubit;
  HandshakeCubit? _handshakeCubit;
  HashcatCubit? _hashcatCubit;
  BettercapCubit? _bettercapCubit;
  SettingsCubit? _settingsCubit;
  VulnerabilitiesCubit? _vulnerabilitiesCubit;
  DosCubit? _dosCubit;
  SharingCubit? _sharingCubit;
  TrustedDevicesCubit? _trustedDevicesCubit;
  HashcatLaunchData? _hashcatData;
  HistoryFeature _historyFeature = HistoryFeature.networkScans;
  bool _historyDetailOpen = false;

  /// Sesiones entrantes ya anunciadas con el modal global.
  final Set<String> _notifiedIncomingPairings = <String>{};

  /// Evita apilar dos modales de vinculación a la vez.
  bool _incomingPairingDialogOpen = false;

  @override
  void initState() {
    super.initState();
    // El banner de confianza es global: el cubit debe sonar el motor aunque
    // Ajustes no esté abierto. La sección reutiliza este mismo cubit.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final trusted = _trustedDevicesCubitOrNull();
      if (!mounted || trusted == null) return;
      unawaited(
        trusted.load().whenComplete(() {
          if (mounted) unawaited(_maybeShowIncoming(trusted));
        }),
      );
    });
  }

  @override
  void dispose() {
    _speedDialOpen.dispose();
    _disposeNmapCubit();
    _disposeHandshakeCubit();
    _disposeHashcatCubit();
    _bettercapCubit?.close();
    _bettercapCubit = null;
    _settingsCubit?.close();
    _settingsCubit = null;
    _trustedDevicesCubit?.close();
    _trustedDevicesCubit = null;
    _disposeVulnerabilitiesCubit();
    _disposeDosCubit();
    _disposeSharingCubit();
    super.dispose();
  }

  void _disposeNmapCubit() {
    _nmapCubit?.close();
    _nmapCubit = null;
  }

  void _disposeVulnerabilitiesCubit() {
    _vulnerabilitiesCubit?.close();
    _vulnerabilitiesCubit = null;
  }

  void _disposeDosCubit() {
    _dosCubit?.close();
    _dosCubit = null;
  }

  void _disposeSharingCubit() {
    _sharingCubit?.close();
    _sharingCubit = null;
  }

  /// Cubit cacheado de Compartir. No llama `load`: el panel lo hace al montar.
  SharingCubit _sharingCubitFor() =>
      _sharingCubit ??= IoCManager.get<SharingCubit>();

  void _disposeHandshakeCubit() {
    _handshakeCubit?.close();
    _handshakeCubit = null;
  }

  void _disposeHashcatCubit() {
    _hashcatCubit?.close();
    _hashcatCubit = null;
  }

  /// Crea el cubit de Hashcat una sola vez por entrada, con el seed vigente.
  HashcatCubit _hashcatCubitFor() =>
      _hashcatCubit ??= IoCManager.get<HashcatCubitFactory>()(_hashcatData);

  NmapCubit _scanCubit() => _nmapCubit ??= IoCManager.get<NmapCubit>();

  HandshakeCubit _captureCubit() =>
      _handshakeCubit ??= IoCManager.get<HandshakeCubit>();

  /// Cubit cacheado del panel Bettercap.
  ///
  /// Se crea al entrar por primera vez y no se destruye al cambiar de feature:
  /// así el motor, los hosts y el plan en curso siguen vivos. Solo `dispose`
  /// del shell lo cierra.
  BettercapCubit _bettercapCubitFor() =>
      _bettercapCubit ??= IoCManager.get<BettercapCubit>();

  /// Cubit cacheado de Ajustes, cerrado al destruir el shell.
  SettingsCubit _settingsCubitFor() =>
      _settingsCubit ??= IoCManager.get<SettingsCubit>();

  /// Cubit cacheado de Dispositivos de confianza, compartido entre la sección
  /// y las acciones del app bar; se cierra al destruir el shell.
  /// Devuelve el cubit de confianza si la composición lo registró.
  ///
  /// En tests mínimos o si el subsistema no está disponible, el shell sigue
  /// funcionando sin banner ni acciones de confianza.
  TrustedDevicesCubit? _trustedDevicesCubitOrNull() {
    final current = _trustedDevicesCubit;
    if (current != null) return current;
    if (!IoCManager.isRegistered<TrustedDevicesCubit>()) return null;
    try {
      return _trustedDevicesCubit = IoCManager.get<TrustedDevicesCubit>();
    } on Object {
      return null;
    }
  }

  /// Cubit cacheado de Vulnerabilidades, recreado al salir de la feature.
  VulnerabilitiesCubit _vulnerabilitiesCubitFor() =>
      _vulnerabilitiesCubit ??= IoCManager.get<VulnerabilitiesCubit>();

  /// Cubit del panel DoS; se cierra al cambiar de feature para detener la
  /// sesión simulada.
  DosCubit _dosCubitFor() => _dosCubit ??= IoCManager.get<DosCubit>();

  void _rescanHost(NmapHost host) {
    _scanCubit().rescanHost(host);
    _cubit.select(FeatureOption.networkScan);
  }

  void _runSuggestion(NmapScanConfig config) {
    _scanCubit().applySuggestion(config);
    _cubit.select(FeatureOption.networkScan);
  }

  /// Precarga Vulnerabilidades con el host elegido en Nmap.
  ///
  /// No inicia el escaneo: pide confirmación, aplica el seed y deja al
  /// operador revisar el plan en el panel de Vulnerabilidades.
  Future<void> _auditHost(NmapHost host) async {
    final seed = const VulnScanSeedMapper().fromNmapHost(host);
    if (seed == null) {
      await _showAuditUnavailable(host);
      return;
    }
    final confirmed = await _confirmAuditHost(host, seed);
    if (!mounted || !confirmed) return;

    _disposeVulnerabilitiesCubit();
    final cubit = _vulnerabilitiesCubitFor();
    unawaited(cubit.applySeed(seed));
    _cubit.select(FeatureOption.vulnerabilityScan);
    if (_cubit.state.panelExpanded) _cubit.togglePanel();
  }

  Future<bool> _confirmAuditHost(NmapHost host, VulnScanSeed seed) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(DdSpacing.md),
        child: DdPanel(
          title: 'Auditar ${host.displayName}',
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.62,
            ),
            child: DdScrollArea(
              buttonSize: 40,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const DdText(
                    'Se precargará el perfil Profundo con lo que Nmap ya '
                    'descubrió. Después podés cambiar de perfil, activar '
                    'OpenVAS o editar el plan antes de escanear.',
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(height: DdSpacing.sm),
                  DdInfoRow(label: 'IPv4', value: seed.address, mono: true),
                  if (seed.hostname != null)
                    DdInfoRow(label: 'Hostname', value: seed.hostname!),
                  DdInfoRow(
                    label: 'Puertos abiertos',
                    value: seed.openTcpPorts.isEmpty
                        ? 'Sin puertos abiertos'
                        : _portsSummary(seed.openTcpPorts),
                    mono: true,
                  ),
                  DdInfoRow(
                    label: 'Puertos web',
                    value: seed.webPorts.isEmpty
                        ? 'Sin servicios web detectados'
                        : _portsSummary(seed.webPorts),
                    mono: true,
                  ),
                  if (seed.findings.isNotEmpty)
                    DdInfoRow(
                      label: 'Hallazgos NSE',
                      value: '${seed.findings.length} ya conocidos',
                    ),
                  const SizedBox(height: DdSpacing.md),
                  DdButton(
                    label: 'Precargar auditoría',
                    icon: Icons.security,
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                  ),
                  const SizedBox(height: DdSpacing.sm),
                  DdButton(
                    label: 'Cancelar',
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return result ?? false;
  }

  Future<void> _showAuditUnavailable(NmapHost host) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(DdSpacing.md),
        child: DdPanel(
          title: 'Auditoría no disponible',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdText(
                'El host ${host.displayName} no tiene una IPv4 válida para el '
                'módulo de Vulnerabilidades. Por ahora solo se admiten hosts '
                'IPv4.',
                variant: DdTextVariant.body,
              ),
              const SizedBox(height: DdSpacing.md),
              DdButton(
                label: 'Cerrar',
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _portsSummary(List<int> ports) {
    const limit = 16;
    final shown = ports.take(limit).join(', ');
    return ports.length > limit ? '$shown +${ports.length - limit}' : shown;
  }

  void _toggleFeaturePanel() {
    _speedDialOpen.value = false;
    _cubit.togglePanel();
  }

  List<DdSpeedDialAction> _speedDialActions(NmapCubit cubit, NmapState state) {
    return [
      if (state.view == NmapResultView.results)
        DdSpeedDialAction(
          icon: Icons.article_outlined,
          label: 'Ver consola',
          onPressed: cubit.showConsole,
        )
      else if (state.canShowResults)
        DdSpeedDialAction(
          icon: Icons.insights_outlined,
          label: 'Ver resultados',
          onPressed: cubit.showResults,
        ),
      if (state.canShowResults) ...[
        DdSpeedDialAction(
          icon: Icons.view_list,
          label: 'Lista de hosts',
          selected:
              state.view == NmapResultView.results &&
              state.resultPane == NmapResultPane.list,
          onPressed: () => cubit.showResultPane(NmapResultPane.list),
        ),
        DdSpeedDialAction(
          icon: Icons.hub_outlined,
          label: 'Topología',
          selected:
              state.view == NmapResultView.results &&
              state.resultPane == NmapResultPane.topology,
          onPressed: () => cubit.showResultPane(NmapResultPane.topology),
        ),
        if (state.selectedHost != null)
          DdSpeedDialAction(
            icon: Icons.security,
            label: 'Auditar host seleccionado',
            onPressed: () {
              _speedDialOpen.value = false;
              final host = state.selectedHost;
              if (host != null) unawaited(_auditHost(host));
            },
          ),
      ],
      DdSpeedDialAction(
        icon: Icons.power_settings_new,
        label: 'Apagar',
        danger: true,
        onPressed: _cubit.closeApp,
      ),
    ];
  }

  List<DdSpeedDialAction> _handshakeSpeedDialActions(
    HandshakeCubit cubit,
    HandshakeState state,
  ) {
    final busy =
        state.phase == HandshakePhase.capturing ||
        state.phase == HandshakePhase.finishing ||
        state.scanning;
    final monitor = state.interfaceMode == WirelessInterfaceMode.monitor;
    return [
      if (state.phase == HandshakePhase.finished)
        DdSpeedDialAction(
          icon: state.view == HandshakeResultView.summary
              ? Icons.notifications_active_outlined
              : Icons.insights_outlined,
          label: state.view == HandshakeResultView.summary
              ? 'Ver eventos'
              : 'Ver resumen',
          onPressed: state.view == HandshakeResultView.summary
              ? cubit.showEvents
              : cubit.showSummary,
        ),
      if (state.scanning)
        DdSpeedDialAction(
          icon: Icons.stop,
          label: 'Detener búsqueda',
          danger: true,
          onPressed: cubit.stopScan,
        ),
      if (!busy)
        DdSpeedDialAction(
          icon: monitor ? Icons.portable_wifi_off : Icons.wifi,
          label: monitor
              ? 'Monitor activo · volver a gestionado'
              : 'WiFi gestionado · reconectar',
          selected: monitor,
          onPressed: cubit.reconnectInterface,
        ),
      if (state.phase != HandshakePhase.configuring)
        DdSpeedDialAction(
          icon: Icons.bar_chart,
          label: 'Estadísticas de captura',
          onPressed: () => _openHandshakeStatsDialog(cubit),
        ),
      DdSpeedDialAction(
        icon: Icons.history,
        label: 'Historial de handshakes',
        onPressed: _openHandshakeHistory,
      ),
      DdSpeedDialAction(
        icon: Icons.power_settings_new,
        label: 'Apagar',
        danger: true,
        onPressed: _cubit.closeApp,
      ),
    ];
  }

  void _openHandshakeHistory() {
    _speedDialOpen.value = false;
    setState(() => _historyFeature = HistoryFeature.handshakes);
    _cubit.select(FeatureOption.history);
  }

  void _openHashcat(HandshakeState state) {
    final conversion = state.conversion;
    if (conversion == null || !conversion.hasHashes) return;
    final active = _cubit.state.selected == FeatureOption.hashcat;
    setState(() {
      _hashcatData = HashcatLaunchData(
        targetLabel: _handshakeTargetLabel(state),
        hashPath: state.hashPath,
        hashCount: conversion.hashCount,
        networks: conversion.networks,
        autoStopped: state.autoStopped,
        captureAt: state.finishedAt ?? state.startedAt,
      );
    });
    // Si la feature no está visible, el cubit se recrea al entrar para que
    // tome el nuevo seed. Si está visible se conserva el que ya está en uso.
    if (!active) _disposeHashcatCubit();
    _cubit.select(FeatureOption.hashcat);
  }

  void _selectFeature(AppShellState state, FeatureOption option) {
    // Bettercap conserva su cubit entre features para no cortar el motor.
    if (option == FeatureOption.bettercap) {
      _bettercapCubitFor();
    }
    setState(() {
      if (option == FeatureOption.history) {
        _historyFeature = HistoryFeature.networkScans;
      }
    });
    _cubit.select(option);
    if (state.panelExpanded) {
      _cubit.togglePanel();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DdScaffold(
      child: BlocConsumer<AppShellCubit, AppShellState>(
        bloc: _cubit,
        listenWhen: (previous, current) =>
            previous.selected != current.selected,
        listener: (context, state) {
          if (state.selected != FeatureOption.networkScan) {
            _disposeNmapCubit();
          }
          if (state.selected != FeatureOption.handshakeCapture &&
              state.selected != FeatureOption.hashcat) {
            _disposeHandshakeCubit();
          }
          if (state.selected != FeatureOption.hashcat) {
            _disposeHashcatCubit();
          }
          if (state.selected != FeatureOption.vulnerabilityScan) {
            _disposeVulnerabilitiesCubit();
          }
          if (state.selected != FeatureOption.dos) {
            _disposeDosCubit();
          }
          if (state.selected != FeatureOption.sharing) {
            _disposeSharingCubit();
          }
          _speedDialOpen.value = false;
          _historyDetailOpen = false;
        },
        builder: (context, state) {
          final compact = DdLayout.isCompact(context);
          return Stack(
            fit: StackFit.expand,
            children: [
              _buildContent(state, compact),
              if (state.panelExpanded) ...[
                Positioned.fill(child: _buildScrim()),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: compact
                      ? AppConstants.compactSidePanelWidth
                      : AppConstants.sidePanelWidth,
                  child: _buildPanel(state, compact),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildScrim() {
    return GestureDetector(
      key: const ValueKey('app-shell-scrim'),
      behavior: HitTestBehavior.opaque,
      onTap: _cubit.togglePanel,
      child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
    );
  }

  Widget _buildPanel(AppShellState state, bool compact) {
    final padding = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact
        ? AppConstants.minTouchTarget
        : AppConstants.largeControlSize;

    return Material(
      color: AppColors.surface,
      elevation: 8,
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: DdText(
                    AppConstants.appName,
                    variant: DdTextVariant.heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: DdSpacing.sm),
                DdIconButton(
                  icon: Icons.chevron_left,
                  size: controlSize,
                  onPressed: _cubit.togglePanel,
                ),
              ],
            ),
            SizedBox(height: compact ? DdSpacing.sm : DdSpacing.md),
            Expanded(
              child: _FeatureList(
                selected: state.selected,
                compact: compact,
                onSelected: (option) => _selectFeature(state, option),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(AppShellState state, bool compact) {
    final padding = compact ? DdSpacing.sm : DdSpacing.md;
    final nmapCubit = state.selected == FeatureOption.networkScan
        ? (_nmapCubit ??= IoCManager.get<NmapCubit>())
        : null;
    final vulnerabilitiesCubit =
        state.selected == FeatureOption.vulnerabilityScan
        ? _vulnerabilitiesCubitFor()
        : null;
    final handshakeCubit = state.selected == FeatureOption.handshakeCapture
        ? _captureCubit()
        : state.selected == FeatureOption.hashcat
        ? _handshakeCubit
        : null;
    final handshakeHeaderCubit =
        state.selected == FeatureOption.handshakeCapture
        ? handshakeCubit
        : null;
    final hashcatCubit = state.selected == FeatureOption.hashcat
        ? _hashcatCubitFor()
        : null;
    final bettercapCubit = state.selected == FeatureOption.bettercap
        ? _bettercapCubitFor()
        : _bettercapCubit;
    final settingsCubit = state.selected == FeatureOption.settings
        ? _settingsCubitFor()
        : null;
    final dosCubit = state.selected == FeatureOption.dos
        ? _dosCubitFor()
        : null;
    final sharingCubit = state.selected == FeatureOption.sharing
        ? _sharingCubitFor()
        : null;
    final hideHeader =
        (state.selected == FeatureOption.history && _historyDetailOpen) ||
        state.selected == FeatureOption.bettercap ||
        state.selected == FeatureOption.routerAudit ||
        state.selected == FeatureOption.sharing;

    final trustedCubit = _trustedDevicesCubitOrNull();
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trustedCubit != null)
          BlocBuilder<TrustedDevicesCubit, TrustedDevicesState>(
            bloc: trustedCubit,
            buildWhen: (previous, current) => previous.banner != current.banner,
            builder: (context, trustedState) {
              final banner = trustedState.banner;
              if (banner == null) return const SizedBox.shrink();
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  padding,
                  compact ? DdSpacing.xs : DdSpacing.sm,
                  padding,
                  0,
                ),
                child: TrustEventBanner(
                  event: banner,
                  onDismiss: trustedCubit.dismissBanner,
                ),
              );
            },
          ),
        if (!hideHeader && hashcatCubit != null)
          _buildHashcatHeaderScope(
            compact,
            cubit: hashcatCubit,
            handshakeCubit: handshakeCubit,
          )
        else if (!hideHeader && nmapCubit != null)
          BlocBuilder<NmapCubit, NmapState>(
            bloc: nmapCubit,
            buildWhen: (previous, current) {
              final stepChanged = previous.step != current.step;
              final phaseChanged = previous.phase != current.phase;
              final nextChanged = previous.canGoNext != current.canGoNext;
              final previousChanged =
                  previous.hasPrevious != current.hasPrevious;
              final viewChanged = previous.view != current.view;
              final paneChanged = previous.resultPane != current.resultPane;
              final reportChanged = previous.report != current.report;
              final savedChanged =
                  previous.historySaved != current.historySaved;
              final hostChanged =
                  previous.selectedHostIndex != current.selectedHostIndex;
              final detailChanged =
                  previous.hostDetailOpen != current.hostDetailOpen;
              return stepChanged ||
                  phaseChanged ||
                  nextChanged ||
                  previousChanged ||
                  viewChanged ||
                  paneChanged ||
                  reportChanged ||
                  savedChanged ||
                  hostChanged ||
                  detailChanged;
            },
            builder: (context, nmapState) => _buildHeader(
              state,
              compact,
              nmapCubit: nmapCubit,
              nmapState: nmapState,
            ),
          )
        else if (!hideHeader && vulnerabilitiesCubit != null)
          BlocBuilder<VulnerabilitiesCubit, VulnerabilitiesState>(
            bloc: vulnerabilitiesCubit,
            buildWhen: (previous, current) =>
                previous.step != current.step ||
                previous.phase != current.phase ||
                previous.hasPrevious != current.hasPrevious ||
                previous.canGoNext != current.canGoNext ||
                previous.selectedFinding != current.selectedFinding ||
                previous.target != current.target ||
                previous.message != current.message,
            builder: (context, vulnerabilitiesState) =>
                _buildVulnerabilitiesHeader(
                  state,
                  compact,
                  cubit: vulnerabilitiesCubit,
                  vulnerabilitiesState: vulnerabilitiesState,
                ),
          )
        else if (!hideHeader && handshakeHeaderCubit != null)
          BlocBuilder<HandshakeCubit, HandshakeState>(
            bloc: handshakeHeaderCubit,
            buildWhen: (previous, current) =>
                previous.phase != current.phase ||
                previous.step != current.step ||
                previous.config != current.config ||
                previous.canGoNext != current.canGoNext ||
                previous.canExecute != current.canExecute ||
                previous.hasPrevious != current.hasPrevious ||
                previous.scanning != current.scanning ||
                previous.stats != current.stats ||
                previous.outcome != current.outcome ||
                previous.autoStopped != current.autoStopped ||
                previous.interfaceMode != current.interfaceMode ||
                previous.elapsed != current.elapsed ||
                previous.historySaved != current.historySaved ||
                previous.view != current.view,
            builder: (context, handshakeState) => _buildHandshakeHeader(
              state,
              compact,
              cubit: handshakeHeaderCubit,
              handshakeState: handshakeState,
            ),
          )
        else if (!hideHeader && dosCubit != null)
          BlocBuilder<DosCubit, DosState>(
            bloc: dosCubit,
            buildWhen: (previous, current) =>
                previous.phase != current.phase ||
                previous.technique != current.technique ||
                previous.family != current.family ||
                previous.target != current.target ||
                previous.params != current.params ||
                previous.isStarting != current.isStarting ||
                previous.isStopping != current.isStopping,
            builder: (context, dosState) => _buildDosHeader(
              state,
              compact,
              cubit: dosCubit,
              dosState: dosState,
            ),
          )
        else if (!hideHeader && settingsCubit != null)
          BlocBuilder<SettingsCubit, SettingsState>(
            bloc: settingsCubit,
            builder: (context, settingsState) =>
                _buildSettingsHeader(compact, settingsCubit, settingsState),
          )
        else if (!hideHeader)
          _buildHeader(state, compact),
        if (!hideHeader)
          SizedBox(height: compact ? DdSpacing.xs : DdSpacing.sm),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(padding, 0, padding, padding),
            child: _contentFor(
              state.selected,
              nmapCubit,
              handshakeCubit,
              hashcatCubit,
              bettercapCubit,
              settingsCubit,
              vulnerabilitiesCubit,
              dosCubit,
              sharingCubit,
            ),
          ),
        ),
      ],
    );
    if (handshakeCubit == null) {
      return _withIncomingPairings(content, trustedCubit);
    }
    return BlocListener<HandshakeCubit, HandshakeState>(
      bloc: handshakeCubit,
      listenWhen: (previous, current) =>
          previous.phase != current.phase ||
          previous.conversion != current.conversion,
      listener: (context, handshakeState) {
        if (handshakeState.phase == HandshakePhase.finished &&
            handshakeState.outcome != HandshakeOutcome.failed &&
            (handshakeState.conversion?.hasHashes ?? false)) {
          _openHashcat(handshakeState);
        }
      },
      child: _withIncomingPairings(content, trustedCubit),
    );
  }

  /// Anuncia las solicitudes de pareo entrantes con un modal global.
  Widget _withIncomingPairings(Widget child, TrustedDevicesCubit? trusted) {
    if (trusted == null) return child;
    return BlocListener<TrustedDevicesCubit, TrustedDevicesState>(
      bloc: trusted,
      listenWhen: (previous, current) =>
          previous.pending != current.pending ||
          (previous.busy && !current.busy),
      listener: (context, _) => unawaited(_maybeShowIncoming(trusted)),
      child: child,
    );
  }

  Future<void> _maybeShowIncoming(TrustedDevicesCubit trusted) async {
    if (!mounted || _incomingPairingDialogOpen) return;

    // Poda IDs ya resueltos: evita crecer sin límite y permite reutilizar un
    // pairingId si el backend lo reciclara.
    final pendingIds = trusted.state.pending
        .map((session) => session.pairingId)
        .toSet();
    _notifiedIncomingPairings.removeWhere((id) => !pendingIds.contains(id));

    while (mounted && !_incomingPairingDialogOpen) {
      // Si otra acción del cubit está en vuelo, no se marca la sesión: el
      // listener vuelve a entrar cuando `busy` baja.
      if (trusted.state.busy) return;
      final session = _nextIncoming(trusted.state.pending);
      if (session == null) return;

      _notifiedIncomingPairings.add(session.pairingId);
      _incomingPairingDialogOpen = true;
      if (!mounted) {
        _incomingPairingDialogOpen = false;
        return;
      }
      final action = await showDialog<IncomingPairingAction>(
        context: context,
        barrierDismissible: false,
        builder: (_) => IncomingPairingDialog(session: session),
      );
      _incomingPairingDialogOpen = false;
      if (!mounted) return;

      switch (action) {
        case IncomingPairingAction.review:
          _openTrustedDevices(session.pairingId);
          return;
        case IncomingPairingAction.reject:
          await trusted.rejectIncoming(session);
          if (!mounted) return;
          if (trusted.state.pending.any(
            (item) => item.pairingId == session.pairingId,
          )) {
            // No se pudo rechazar (busy/red): dejar que se vuelva a anunciar.
            _notifiedIncomingPairings.remove(session.pairingId);
            return;
          }
        case null:
          // El modal se cerró por navegación/desmontaje: la sesión sigue
          // pendiente en Ajustes y ya no se vuelve a anunciar.
          return;
      }
    }
  }

  PairingSessionView? _nextIncoming(List<PairingSessionView> pending) {
    for (final session in pending) {
      if (session.role != PairingRole.responder) continue;
      if (session.phase.isTerminal) continue;
      if (_notifiedIncomingPairings.contains(session.pairingId)) continue;
      return session;
    }
    return null;
  }

  void _openTrustedDevices(String pairingId) {
    _cubit.select(FeatureOption.settings);
    _settingsCubitFor().selectSection(SettingsSection.trustedDevices);
    _trustedDevicesCubitOrNull()?.selectPending(pairingId);
  }

  Widget _buildHandshakeHeader(
    AppShellState state,
    bool compact, {
    required HandshakeCubit cubit,
    required HandshakeState handshakeState,
  }) {
    final padding = compact ? DdSpacing.xs : DdSpacing.md;
    final gap = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact ? 40.0 : 48.0;
    final configuring = handshakeState.phase == HandshakePhase.configuring;
    final dialIcon = switch (handshakeState.interfaceMode) {
      WirelessInterfaceMode.monitor => Icons.portable_wifi_off,
      WirelessInterfaceMode.managed => Icons.wifi,
      WirelessInterfaceMode.unknown => Icons.wifi_find,
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
        padding,
        compact ? DdSpacing.xs : DdSpacing.md,
        padding,
        0,
      ),
      child: Row(
        children: [
          DdIconButton(
            icon: Icons.menu,
            size: controlSize,
            onPressed: _toggleFeaturePanel,
          ),
          SizedBox(width: gap),
          if (configuring) ...[
            Semantics(
              button: true,
              label: 'Paso anterior',
              child: DdIconButton(
                icon: Icons.chevron_left,
                size: controlSize,
                onPressed: handshakeState.hasPrevious
                    ? cubit.previousStep
                    : null,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  state.selected.label,
                  variant: compact ? DdTextVariant.body : DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                DdText(
                  _handshakeSubtitle(handshakeState),
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (configuring) ...[
            const SizedBox(width: DdSpacing.xs),
            if (handshakeState.step == HandshakeStep.confirm)
              Semantics(
                button: true,
                label: 'Iniciar captura',
                child: Tooltip(
                  message: 'Iniciar captura',
                  child: DdIconButton(
                    key: const ValueKey<String>('handshake-start'),
                    icon: Icons.play_arrow,
                    size: controlSize,
                    selected: handshakeState.canExecute,
                    onPressed: handshakeState.canExecute ? cubit.start : null,
                  ),
                ),
              )
            else
              Semantics(
                button: true,
                label: 'Paso siguiente',
                child: DdIconButton(
                  icon: Icons.chevron_right,
                  size: controlSize,
                  onPressed: handshakeState.canGoNext ? cubit.nextStep : null,
                ),
              ),
          ],
          if (handshakeState.phase == HandshakePhase.capturing) ...[
            Semantics(
              button: true,
              label: 'Terminar captura',
              child: DdIconButton(
                key: const ValueKey<String>('handshake-appbar-stop'),
                icon: Icons.stop_circle_outlined,
                size: controlSize,
                danger: true,
                onPressed: cubit.stop,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
          SizedBox(width: gap),
          DdSpeedDial(
            actions: _handshakeSpeedDialActions(cubit, handshakeState),
            icon: dialIcon,
            size: controlSize,
            badge: handshakeState.historySaved,
            openCloseDial: _speedDialOpen,
          ),
        ],
      ),
    );
  }

  void _openHandshakeStatsDialog(HandshakeCubit cubit) {
    _speedDialOpen.value = false;
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(DdSpacing.md),
          child: DdPanel(
            title: 'Estadísticas de captura',
            child: BlocBuilder<HandshakeCubit, HandshakeState>(
              bloc: cubit,
              buildWhen: (previous, current) =>
                  previous.stats != current.stats ||
                  previous.config != current.config ||
                  previous.conversion != current.conversion ||
                  previous.outcome != current.outcome ||
                  previous.autoStopped != current.autoStopped ||
                  previous.capturePath != current.capturePath ||
                  previous.finishing != current.finishing,
              builder: (context, state) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: DdLayout.isCompact(context) ? 160 : 240,
                      child: DdScrollArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            HandshakeMetrics(stats: state.stats),
                            const SizedBox(height: DdSpacing.sm),
                            DdInfoRow(label: 'Red', value: _auditTarget(state)),
                            DdInfoRow(
                              label: 'Completos',
                              value: '${state.stats.complete}',
                            ),
                            DdInfoRow(
                              label: 'Errores',
                              value: '${state.stats.errors}',
                            ),
                            DdInfoRow(
                              label: 'Estado',
                              value: state.autoStopped
                                  ? 'Handshake detectado'
                                  : handshakeOutcomeLabel(state.outcome),
                            ),
                            DdInfoRow(
                              label: 'Captura',
                              value: state.rawCapturePath ?? '—',
                              mono: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: DdSpacing.md),
                    DdButton(
                      label: 'Cerrar',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  String _handshakeSubtitle(HandshakeState state) {
    return switch (state.phase) {
      HandshakePhase.configuring =>
        'Paso ${state.step.index + 1}/${HandshakeStep.values.length} · '
            '${state.step.label}'
            '${state.scanning ? ' · Buscando…' : ''}',
      HandshakePhase.capturing =>
        'Capturando · ${Format.uptime(state.elapsed?.inSeconds ?? 0)} · '
            '${_handshakeTargetLabel(state)}',
      HandshakePhase.finishing => 'Procesando hashes…',
      HandshakePhase.finished =>
        '${state.conversion?.hashCount ?? 0} hashes · '
            '${state.autoStopped ? 'Handshake detectado' : handshakeOutcomeLabel(state.outcome)}',
    };
  }

  String _handshakeTargetLabel(HandshakeState state) {
    final targets = state.config.targets;
    return switch (targets.length) {
      0 => 'Todas las redes',
      1 => targets.first.displayName,
      _ => '${targets.length} redes',
    };
  }

  String _auditTarget(HandshakeState state) {
    final targets = state.config.targets;
    return switch (targets.length) {
      0 => 'Todas las redes',
      1 => '${targets.first.displayName} (${targets.first.bssid})',
      _ => '${targets.length} redes',
    };
  }

  /// Compact appbar for the settings feature.
  ///
  /// Section arrows replace the old in-panel tabs and the save action moves
  /// here as an icon, leaving the body free for the active section.
  Widget _buildSettingsHeader(
    bool compact,
    SettingsCubit cubit,
    SettingsState settingsState,
  ) {
    final padding = compact ? DdSpacing.xs : DdSpacing.md;
    final gap = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact ? 40.0 : 48.0;
    final section = settingsState.section;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        padding,
        compact ? DdSpacing.xs : DdSpacing.md,
        padding,
        0,
      ),
      child: Row(
        children: [
          DdIconButton(
            icon: Icons.menu,
            size: controlSize,
            onPressed: _toggleFeaturePanel,
          ),
          SizedBox(width: gap),
          Semantics(
            button: true,
            label: 'Sección anterior',
            child: DdIconButton(
              key: const ValueKey<String>('settings-prev-section'),
              icon: Icons.chevron_left,
              size: controlSize,
              onPressed: cubit.previousSection,
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Icon(
            switch (section) {
              SettingsSection.general => Icons.tune,
              SettingsSection.trustedDevices => Icons.verified_user_outlined,
              SettingsSection.bettercap => Icons.radar_outlined,
              SettingsSection.openvas => Icons.dns_outlined,
              SettingsSection.remoteControl => Icons.bluetooth,
              SettingsSection.usbPort => Icons.usb,
            },
            key: const ValueKey<String>('settings-section-icon'),
            size: compact ? 24 : 28,
            color: AppColors.primary,
          ),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  section.headerTitle,
                  variant: compact ? DdTextVariant.body : DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                DdText(
                  section.headerSubtitle,
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Semantics(
            button: true,
            label: 'Sección siguiente',
            child: DdIconButton(
              key: const ValueKey<String>('settings-next-section'),
              icon: Icons.chevron_right,
              size: controlSize,
              onPressed: cubit.nextSection,
            ),
          ),
          SizedBox(width: gap),
          if (section == SettingsSection.trustedDevices) ...[
            if (_trustedDevicesCubitOrNull() case final trusted?)
              BlocBuilder<TrustedDevicesCubit, TrustedDevicesState>(
                bloc: trusted,
                builder: (context, trustedState) => _buildTrustedDevicesActions(
                  trusted,
                  trustedState,
                  controlSize,
                ),
              ),
            SizedBox(width: gap),
          ] else if (section != SettingsSection.openvas &&
              section != SettingsSection.remoteControl &&
              section != SettingsSection.usbPort) ...[
            Semantics(
              button: true,
              label: 'Guardar ajustes',
              child: DdIconButton(
                key: const ValueKey<String>('settings-save'),
                icon: Icons.save,
                size: controlSize,
                onPressed: settingsState.isLoading || settingsState.isSaving
                    ? null
                    : cubit.save,
              ),
            ),
            SizedBox(width: gap),
          ],
          Semantics(
            button: true,
            label: 'Apagar',
            child: DdIconButton(
              icon: Icons.power_settings_new,
              size: controlSize,
              onPressed: _cubit.closeApp,
            ),
          ),
        ],
      ),
    );
  }

  /// Acciones de vinculación para el app bar de Dispositivos de confianza.
  ///
  /// Solo iconos con Semantics; el cuerpo no repite botones.
  Widget _buildTrustedDevicesActions(
    TrustedDevicesCubit cubit,
    TrustedDevicesState state,
    double size,
  ) {
    if (!state.pairingActive) {
      return Semantics(
        button: true,
        label: 'Vincular dispositivo',
        child: DdIconButton(
          key: const ValueKey<String>('trusted-pair-start'),
          icon: Icons.add_link,
          size: size,
          onPressed: state.canStart ? cubit.startPairing : null,
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: 'Confirmar vinculación',
          child: DdIconButton(
            key: const ValueKey<String>('trusted-pair-confirm'),
            icon: Icons.link,
            size: size,
            onPressed: state.canConfirm ? cubit.pair : null,
          ),
        ),
        const SizedBox(width: DdSpacing.xs),
        Semantics(
          button: true,
          label: 'Cancelar vinculación',
          child: DdIconButton(
            key: const ValueKey<String>('trusted-pair-cancel'),
            icon: Icons.close,
            size: size,
            onPressed: state.canCancel ? cubit.cancelPairing : null,
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(
    AppShellState state,
    bool compact, {
    NmapCubit? nmapCubit,
    NmapState? nmapState,
  }) {
    final padding = compact ? DdSpacing.xs : DdSpacing.md;
    final gap = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact ? 40.0 : 48.0;
    final configuring = nmapState?.phase == NmapPhase.configuring;
    final finished = nmapState?.phase == NmapPhase.finished;
    final results =
        finished &&
        nmapState?.view == NmapResultView.results &&
        nmapState?.report != null;
    final host = results ? nmapState!.selectedHost : null;
    final hostCount = results ? nmapState!.reportHosts.length : 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        padding,
        compact ? DdSpacing.xs : DdSpacing.md,
        padding,
        0,
      ),
      child: Row(
        children: [
          DdIconButton(
            icon: Icons.menu,
            size: controlSize,
            onPressed: _toggleFeaturePanel,
          ),
          SizedBox(width: gap),
          if (nmapCubit != null && configuring) ...[
            Semantics(
              button: true,
              label: 'Paso anterior',
              child: DdIconButton(
                icon: Icons.chevron_left,
                size: controlSize,
                onPressed: nmapState!.hasPrevious
                    ? nmapCubit.previousStep
                    : null,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
          if (nmapCubit != null && results && hostCount > 1) ...[
            Semantics(
              button: true,
              label: 'Host anterior',
              child: DdIconButton(
                icon: Icons.chevron_left,
                size: controlSize,
                onPressed: nmapCubit.previousHost,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
            Semantics(
              button: true,
              label: 'Host siguiente',
              child: DdIconButton(
                icon: Icons.chevron_right,
                size: controlSize,
                onPressed: nmapCubit.nextHost,
              ),
            ),
            SizedBox(width: gap),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  state.selected.label,
                  variant: compact ? DdTextVariant.body : DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (host != null)
                  _hostSubtitle(nmapState!, host)
                else if (_subtitle(nmapState) != null)
                  DdText(
                    _subtitle(nmapState)!,
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (nmapCubit != null && configuring) ...[
            const SizedBox(width: DdSpacing.xs),
            Semantics(
              button: true,
              label: 'Paso siguiente',
              child: DdIconButton(
                icon: Icons.chevron_right,
                size: controlSize,
                onPressed: nmapState!.canGoNext ? nmapCubit.nextStep : null,
              ),
            ),
          ],
          SizedBox(width: gap),
          if (nmapCubit != null && finished && nmapState!.canShowResults)
            _speedDial(nmapCubit, nmapState, controlSize)
          else
            PowerDial(
              cubit: widget.powerCubit,
              onExit: _cubit.closeApp,
              size: controlSize,
            ),
        ],
      ),
    );
  }

  /// App bar for Vulnerabilidades: the step chevrons live here, like Nmap, so
  /// the panel body only holds the step content.
  Widget _buildVulnerabilitiesHeader(
    AppShellState state,
    bool compact, {
    required VulnerabilitiesCubit cubit,
    required VulnerabilitiesState vulnerabilitiesState,
  }) {
    final padding = compact ? DdSpacing.xs : DdSpacing.md;
    final gap = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact ? 40.0 : 48.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        padding,
        compact ? DdSpacing.xs : DdSpacing.md,
        padding,
        0,
      ),
      child: Row(
        children: [
          DdIconButton(
            icon: Icons.menu,
            size: controlSize,
            onPressed: _toggleFeaturePanel,
          ),
          SizedBox(width: gap),
          Semantics(
            button: true,
            label: 'Paso anterior',
            child: DdIconButton(
              key: const ValueKey<String>('vuln-step-previous'),
              icon: Icons.chevron_left,
              size: controlSize,
              onPressed: vulnerabilitiesState.hasPrevious
                  ? cubit.previousStep
                  : null,
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  state.selected.label,
                  variant: compact ? DdTextVariant.body : DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                DdText(
                  _vulnerabilitiesSubtitle(vulnerabilitiesState),
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Semantics(
            button: true,
            label: 'Paso siguiente',
            child: DdIconButton(
              key: const ValueKey<String>('vuln-step-next'),
              icon: Icons.chevron_right,
              size: controlSize,
              onPressed: vulnerabilitiesState.canGoNext ? cubit.nextStep : null,
            ),
          ),
          SizedBox(width: gap),
          Semantics(
            button: true,
            label: 'Apagar',
            child: DdIconButton(
              icon: Icons.power_settings_new,
              size: controlSize,
              onPressed: _cubit.closeApp,
            ),
          ),
        ],
      ),
    );
  }

  /// App bar for the DoS wizard: mirrors the Nmap/Vulnerabilidades chevrons so
  /// both back and next actions live in the shell header instead of the panel
  /// footer.
  Widget _buildDosHeader(
    AppShellState state,
    bool compact, {
    required DosCubit cubit,
    required DosState dosState,
  }) {
    final padding = compact ? DdSpacing.xs : DdSpacing.md;
    final gap = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact ? 40.0 : 48.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        padding,
        compact ? DdSpacing.xs : DdSpacing.md,
        padding,
        0,
      ),
      child: Row(
        children: [
          DdIconButton(
            icon: Icons.menu,
            size: controlSize,
            onPressed: _toggleFeaturePanel,
          ),
          SizedBox(width: gap),
          Semantics(
            button: true,
            label: 'Paso anterior',
            child: DdIconButton(
              key: const ValueKey<String>('dos-step-previous'),
              icon: Icons.chevron_left,
              size: controlSize,
              onPressed: dosState.canGoBack ? cubit.back : null,
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  state.selected.label,
                  variant: compact ? DdTextVariant.body : DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                DdText(
                  dosState.phaseLabel,
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (dosState.canGoNext) ...[
            Semantics(
              button: true,
              label: 'Paso siguiente',
              child: DdIconButton(
                key: const ValueKey<String>('dos-step-next'),
                icon: Icons.chevron_right,
                size: controlSize,
                onPressed: cubit.next,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
          if (dosState.phase == DosPhase.confirming)
            Semantics(
              button: true,
              label: 'Iniciar',
              child: Tooltip(
                message: 'Iniciar',
                child: DdIconButton(
                  key: const ValueKey<String>('dos-start'),
                  icon: Icons.play_arrow,
                  size: controlSize,
                  selected: dosState.canStart,
                  onPressed: dosState.canStart ? cubit.start : null,
                ),
              ),
            )
          else if (dosState.phase == DosPhase.running)
            Semantics(
              button: true,
              label: 'Detener',
              child: Tooltip(
                message: 'Detener',
                child: DdIconButton(
                  key: const ValueKey<String>('dos-stop'),
                  icon: Icons.stop_circle_outlined,
                  size: controlSize,
                  danger: !dosState.isStopping,
                  onPressed: dosState.isStopping ? null : cubit.stop,
                ),
              ),
            ),
          SizedBox(width: gap),
          PowerDial(
            cubit: widget.powerCubit,
            onExit: _cubit.closeApp,
            size: controlSize,
          ),
        ],
      ),
    );
  }

  String _vulnerabilitiesSubtitle(VulnerabilitiesState state) {
    final step = state.step;
    final label = step == VulnerabilitiesStep.detection
        ? 'Detección'
        : 'Explotación';
    final running =
        state.phase == VulnRunPhase.running ||
        state.phase == VulnRunPhase.finishing;
    final parts = <String>[
      'Paso ${step.index + 1}/${VulnerabilitiesStep.values.length}',
      label,
      if (state.target.isValid) state.target.toNmapText(),
      if (running)
        step == VulnerabilitiesStep.detection ? 'Escaneando…' : 'Explotando…',
    ];
    return parts.join(' · ');
  }

  Widget _hostSubtitle(NmapState state, NmapHost host) {
    final hostname = host.hostnames.isEmpty ? null : host.hostnames.first;
    final details = <String>[
      '${state.selectedHostNumber}/${state.reportHosts.length}',
      host.address,
      ?hostname,
    ].join(' · ');
    return Row(
      children: [
        Semantics(
          label: 'Estado del host: ${_hostStatusLabel(host.status)}',
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: _hostStatusColor(host.status),
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: DdSpacing.xs),
        Expanded(
          child: DdText(
            details,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _speedDial(NmapCubit cubit, NmapState nmapState, double size) {
    return DdSpeedDial(
      actions: _speedDialActions(cubit, nmapState),
      size: size,
      badge: nmapState.historySaved,
      openCloseDial: _speedDialOpen,
    );
  }

  String? _subtitle(NmapState? state) {
    return switch (state?.phase) {
      NmapPhase.configuring =>
        'Paso ${state!.step.index + 1}/${NmapStep.values.length} · '
            '${state.step.label}',
      NmapPhase.running => 'Ejecutando… · ${state!.config.targets}',
      NmapPhase.finished => _resultSubtitle(state!),
      null => null,
    };
  }

  Color _hostStatusColor(NmapHostStatus status) {
    return switch (status) {
      NmapHostStatus.up => AppColors.success,
      NmapHostStatus.down => AppColors.danger,
      NmapHostStatus.unknown => AppColors.textSecondary,
    };
  }

  String _hostStatusLabel(NmapHostStatus status) {
    return switch (status) {
      NmapHostStatus.up => 'Activo',
      NmapHostStatus.down => 'Caído',
      NmapHostStatus.unknown => 'Desconocido',
    };
  }

  String _resultSubtitle(NmapState state) {
    final report = state.report;
    final hosts = report?.visibleHosts.length ?? 0;
    final openPorts = report?.openPortCount ?? 0;
    final target = state.config.targets;
    final saved = state.historySaved ? ' · Guardado' : '';
    return '$target · $hosts hosts · $openPorts abiertos$saved';
  }

  Widget _buildHashcatHeaderScope(
    bool compact, {
    required HashcatCubit cubit,
    HandshakeCubit? handshakeCubit,
  }) {
    Widget buildHeader(HashcatState hs, HandshakeState? handshake) {
      return _buildHashcatHeader(
        hs,
        handshake,
        compact,
        cubit,
        onReconnect: handshakeCubit?.reconnectInterface,
      );
    }

    if (handshakeCubit == null) {
      return BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        buildWhen: _hashcatHeaderChanged,
        builder: (context, hs) => buildHeader(hs, null),
      );
    }
    return BlocBuilder<HandshakeCubit, HandshakeState>(
      bloc: handshakeCubit,
      buildWhen: (previous, current) =>
          previous.interfaceMode != current.interfaceMode ||
          previous.managementMessage != current.managementMessage,
      builder: (context, handshake) => BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        buildWhen: _hashcatHeaderChanged,
        builder: (context, hs) => buildHeader(hs, handshake),
      ),
    );
  }

  bool _hashcatHeaderChanged(HashcatState previous, HashcatState current) {
    return previous.view != current.view ||
        previous.step != current.step ||
        previous.phase != current.phase ||
        previous.selectedHash != current.selectedHash ||
        previous.progressDone != current.progressDone ||
        previous.progressTotal != current.progressTotal ||
        previous.temperatureC != current.temperatureC ||
        previous.thermalLevel != current.thermalLevel ||
        previous.pausedByThermal != current.pausedByThermal ||
        previous.job?.id != current.job?.id ||
        previous.job?.status != current.job?.status;
  }

  /// Compact single-row appbar for the Hashcat feature.
  ///
  /// It owns the capture context (target, hashes, phase, progress and
  /// temperature), the wizard step arrows and the contextual speed dial (panel
  /// views, WiFi mode shortcut and power), so the panel body keeps only wizard
  /// content.
  Widget _buildHashcatHeader(
    HashcatState hs,
    HandshakeState? handshake,
    bool compact,
    HashcatCubit cubit, {
    VoidCallback? onReconnect,
  }) {
    final padding = compact ? DdSpacing.xs : DdSpacing.md;
    final gap = compact ? DdSpacing.sm : DdSpacing.md;
    final controlSize = compact ? 40.0 : 48.0;
    final monitor = handshake?.interfaceMode == WirelessInterfaceMode.monitor;
    final showReconnect = onReconnect != null;
    // Mirror HashcatPanel: the wizard (and its chevrons) is visible only while
    // there is no execution view. A finished job keeps the chevrons hidden
    // until the operator returns with "Volver".
    final showRun =
        hs.phase == HashcatPhase.starting ||
        hs.phase == HashcatPhase.running ||
        hs.phase == HashcatPhase.paused ||
        hs.phase == HashcatPhase.finished ||
        (hs.phase == HashcatPhase.failed && hs.job != null);
    final showStepNav = hs.view == HashcatPanelView.wizard && !showRun;
    final subtitleColor = hs.pausedByThermal
        ? AppColors.danger
        : hs.thermalLevel == HashcatThermalLevel.normal
        ? AppColors.textSecondary
        : AppColors.warning;
    final subtitle = [
      if (showStepNav)
        'Paso ${hs.step.index + 1}/${HashcatWizardStep.values.length} · '
            '${hs.step.label}',
      if (hs.hashesLabel.isNotEmpty) hs.hashesLabel,
      if (hs.phase != HashcatPhase.idle) hs.phaseLabel,
      if (hs.activeProgressLabel.isNotEmpty) hs.activeProgressLabel,
      ?hs.temperatureLabel,
    ].join(' · ');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        padding,
        compact ? DdSpacing.xs : DdSpacing.md,
        padding,
        0,
      ),
      child: Row(
        children: [
          DdIconButton(
            icon: Icons.menu,
            size: controlSize,
            onPressed: _toggleFeaturePanel,
          ),
          SizedBox(width: gap),
          if (showStepNav) ...[
            Semantics(
              button: true,
              label: 'Paso anterior',
              child: DdIconButton(
                key: const ValueKey<String>('hashcat-step-previous'),
                icon: Icons.chevron_left,
                size: controlSize,
                onPressed: hs.step.previous == null ? null : cubit.previousStep,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  hs.targetLabel,
                  variant: compact ? DdTextVariant.body : DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle.isNotEmpty)
                  DdText(
                    subtitle,
                    variant: DdTextVariant.caption,
                    color: subtitleColor,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (showStepNav) ...[
            const SizedBox(width: DdSpacing.xs),
            Semantics(
              button: true,
              label: 'Paso siguiente',
              child: DdIconButton(
                key: const ValueKey<String>('hashcat-step-next'),
                icon: Icons.chevron_right,
                size: controlSize,
                onPressed: hs.step.next == null ? null : cubit.nextStep,
              ),
            ),
          ],
          SizedBox(width: gap),
          DdSpeedDial(
            size: controlSize,
            openCloseDial: _speedDialOpen,
            actions: _hashcatSpeedDialActions(
              cubit,
              hs,
              monitor: monitor,
              onReconnect: showReconnect ? onReconnect : null,
            ),
          ),
        ],
      ),
    );
  }

  List<DdSpeedDialAction> _hashcatSpeedDialActions(
    HashcatCubit cubit,
    HashcatState hs, {
    required bool monitor,
    VoidCallback? onReconnect,
  }) {
    return [
      DdSpeedDialAction(
        icon: Icons.tune,
        label: 'Asistente',
        selected: hs.view == HashcatPanelView.wizard,
        onPressed: () => cubit.setView(HashcatPanelView.wizard),
      ),
      DdSpeedDialAction(
        icon: Icons.visibility,
        label: 'Hashes capturados',
        selected: hs.view == HashcatPanelView.hashes,
        onPressed: () => cubit.setView(HashcatPanelView.hashes),
      ),
      DdSpeedDialAction(
        icon: Icons.work_outline,
        label: 'Jobs guardados',
        selected: hs.view == HashcatPanelView.jobs,
        onPressed: () => cubit.setView(HashcatPanelView.jobs),
      ),
      if (onReconnect != null)
        DdSpeedDialAction(
          icon: monitor ? Icons.portable_wifi_off : Icons.wifi,
          label: monitor ? 'Volver a modo gestionado' : 'Reconectar WiFi',
          selected: monitor,
          onPressed: onReconnect,
        ),
      DdSpeedDialAction(
        icon: Icons.power_settings_new,
        label: 'Apagar',
        danger: true,
        onPressed: _cubit.closeApp,
      ),
    ];
  }

  Widget _buildHashcat(
    HashcatCubit hashcatCubit,
    HandshakeCubit? handshakeCubit,
  ) {
    void share(String jobId) {
      _sharingCubitFor().focusJob(jobId);
      _cubit.select(FeatureOption.sharing);
    }

    if (handshakeCubit == null) {
      return HashcatPanel(cubit: hashcatCubit, onShareJob: share);
    }
    return BlocBuilder<HandshakeCubit, HandshakeState>(
      bloc: handshakeCubit,
      buildWhen: (previous, current) =>
          previous.managementMessage != current.managementMessage,
      builder: (context, handshakeState) => HashcatPanel(
        cubit: hashcatCubit,
        message: handshakeState.managementMessage,
        onShareJob: share,
      ),
    );
  }

  Widget _contentFor(
    FeatureOption option,
    NmapCubit? nmapCubit,
    HandshakeCubit? handshakeCubit,
    HashcatCubit? hashcatCubit,
    BettercapCubit? bettercapCubit,
    SettingsCubit? settingsCubit,
    VulnerabilitiesCubit? vulnerabilitiesCubit,
    DosCubit? dosCubit,
    SharingCubit? sharingCubit,
  ) => switch (option) {
    FeatureOption.home => const HomePanel(),
    FeatureOption.networkScan => NmapPanel(
      cubit: nmapCubit,
      ownsCubit: false,
      onAuditVulnerabilities: _auditHost,
    ),
    FeatureOption.handshakeCapture => HandshakePanel(
      cubit: handshakeCubit,
      ownsCubit: false,
    ),
    FeatureOption.hashcat => _buildHashcat(hashcatCubit!, handshakeCubit),
    FeatureOption.sharing => SharingPanel(
      cubit: sharingCubit,
      ownsCubit: false,
      onTogglePanel: _cubit.togglePanel,
    ),
    FeatureOption.bettercap => BettercapPanel(
      cubit: bettercapCubit,
      ownsCubit: false,
      onTogglePanel: _cubit.togglePanel,
      onPowerOff: _cubit.closeApp,
    ),
    FeatureOption.routerAudit => RouterAuditPanel(
      onTogglePanel: _cubit.togglePanel,
      onPowerOff: _cubit.closeApp,
    ),
    FeatureOption.dos => DosPanel(cubit: dosCubit, ownsCubit: false),
    FeatureOption.history => HistoryPanel(
      key: ValueKey<HistoryFeature>(_historyFeature),
      initialFeature: _historyFeature,
      onRescanHost: _rescanHost,
      onRunSuggestion: _runSuggestion,
      onAuditVulnerabilities: _auditHost,
      onDetailChanged: (open) {
        if (_historyDetailOpen != open) {
          setState(() => _historyDetailOpen = open);
        }
      },
    ),
    FeatureOption.settings => SettingsPanel(
      cubit: settingsCubit,
      ownsCubit: false,
      trustedDevicesCubit: _trustedDevicesCubitOrNull(),
    ),
    FeatureOption.vulnerabilityScan => VulnerabilitiesPanel(
      cubit: vulnerabilitiesCubit,
      ownsCubit: false,
    ),
  };
}

/// Feature list with button-based paging.
///
/// When there are more features than fit in the panel, the up/down buttons
/// move between pages. The list is never scrolled with a [ScrollView].
class _FeatureList extends StatefulWidget {
  const _FeatureList({
    required this.selected,
    required this.onSelected,
    required this.compact,
  });

  final FeatureOption selected;
  final ValueChanged<FeatureOption> onSelected;
  final bool compact;

  @override
  State<_FeatureList> createState() => _FeatureListState();
}

class _FeatureListState extends State<_FeatureList> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final itemHeight = widget.compact
        ? AppConstants.minTouchTarget
        : AppConstants.largeControlSize;
    final itemGap = widget.compact ? DdSpacing.sm : DdSpacing.md;
    final itemExtent = itemHeight + itemGap;
    final pagerHeight = widget.compact
        ? AppConstants.minTouchTarget
        : AppConstants.largeControlSize;

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = math.max(
          0.0,
          constraints.maxHeight - pagerHeight - DdSpacing.sm,
        );
        final perPage = math.max(1, (available / itemExtent).floor());
        final total = FeatureOption.values.length;
        final pageCount = math.max(1, (total / perPage).ceil());
        final page = math.min(_page, pageCount - 1);
        final start = page * perPage;
        final end = math.min(start + perPage, total);
        final visible = FeatureOption.values.sublist(start, end);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final option in visible)
                    Padding(
                      padding: EdgeInsets.only(bottom: itemGap),
                      child: SizedBox(
                        height: itemHeight,
                        child: DdButton(
                          label: option.label,
                          icon: option.icon,
                          selected: widget.selected == option,
                          dense: widget.compact,
                          onPressed: () => widget.onSelected(option),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: pagerHeight,
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Desplazar panel hacia arriba',
                    child: DdIconButton(
                      key: const ValueKey<String>('feature-panel-page-up'),
                      icon: Icons.keyboard_arrow_up,
                      size: pagerHeight,
                      onPressed: page > 0
                          ? () => setState(() => _page = page - 1)
                          : null,
                    ),
                  ),
                  const SizedBox(width: DdSpacing.sm),
                  Expanded(
                    child: Center(
                      child: DdText(
                        '${page + 1}/$pageCount',
                        variant: DdTextVariant.caption,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: DdSpacing.sm),
                  Semantics(
                    button: true,
                    label: 'Desplazar panel hacia abajo',
                    child: DdIconButton(
                      key: const ValueKey<String>('feature-panel-page-down'),
                      icon: Icons.keyboard_arrow_down,
                      size: pagerHeight,
                      onPressed: page < pageCount - 1
                          ? () => setState(() => _page = page + 1)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
