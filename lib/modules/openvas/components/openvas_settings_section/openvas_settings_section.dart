import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/openvas/components/openvas_settings_section/cubit/open_vas_settings_cubit.dart';
import 'package:dry_devil/modules/openvas/components/openvas_settings_section/cubit/open_vas_settings_state.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_requirement.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_runtime_snapshot.dart';

/// OpenVAS section of Settings.
///
/// Renders the local runtime, the environment requirements, the bridge
/// endpoint and the LAN discovery results. Every action is delegated to
/// [OpenVasSettingsCubit]; the widget never talks to a service directly and
/// never shows a keyboard. The Settings panel already provides the scroll
/// area, so the section is a plain [Column].
final class OpenVasSettingsSection extends StatefulWidget {
  const OpenVasSettingsSection({super.key, this.cubit});

  final OpenVasSettingsCubit? cubit;

  @override
  State<OpenVasSettingsSection> createState() => _OpenVasSettingsSectionState();
}

class _OpenVasSettingsSectionState extends State<OpenVasSettingsSection> {
  late final bool _ownsCubit = widget.cubit == null;
  late final OpenVasSettingsCubit _cubit =
      widget.cubit ?? IoCManager.get<OpenVasSettingsCubit>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.init();
    });
  }

  @override
  void dispose() {
    if (_ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OpenVasSettingsCubit, OpenVasSettingsState>(
      bloc: _cubit,
      builder: (context, state) => _OpenVasView(state: state, cubit: _cubit),
    );
  }
}

class _OpenVasView extends StatelessWidget {
  const _OpenVasView({required this.state, required this.cubit});

  final OpenVasSettingsState state;
  final OpenVasSettingsCubit cubit;

  @override
  Widget build(BuildContext context) {
    final snapshot = state.snapshot;

    if (snapshot == null && state.isLoading) {
      return const DdProgress(label: 'Leyendo OpenVAS…');
    }

    final installed = snapshot?.isInstalled ?? false;
    final running = snapshot?.isRunning ?? false;
    final endpoint = snapshot?.endpoint;
    final requirements =
        snapshot?.requirements.items ?? const <OpenVasRequirement>[];
    final publishedUrl = snapshot?.publishedUrl;
    final busy = state.isBusy;
    final (statusColor, statusLabel) = _status(snapshot);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DdStatusIndicator(color: statusColor, label: statusLabel),
        if (state.error != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(message: state.error!),
        ],
        if (state.message != null) ...[
          const SizedBox(height: DdSpacing.xs),
          DdText(
            state.message!,
            variant: DdTextVariant.caption,
            color: AppColors.success,
          ),
        ],
        const SizedBox(height: DdSpacing.sm),
        DdPanel(
          title: 'Requisitos del sistema',
          child: requirements.isEmpty
              ? const DdText(
                  'Requisitos no disponibles.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final requirement in requirements)
                      _RequirementRow(requirement: requirement),
                  ],
                ),
        ),
        if (publishedUrl != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdInfoRow(label: 'URL publicada', value: publishedUrl, mono: true),
        ],
        const SizedBox(height: DdSpacing.xs),
        DdInfoRow(label: 'Servidor', value: _endpointLabel(endpoint)),
        const SizedBox(height: DdSpacing.sm),
        if (!installed) ...[
          DdButton(
            key: const ValueKey<String>('openvas-install'),
            label: 'Instalar OpenVAS',
            icon: Icons.download,
            onPressed: busy ? null : cubit.install,
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Descarga varios GB. El primer feed NVT puede tardar '
            '20–45 minutos.',
            variant: DdTextVariant.caption,
            color: AppColors.info,
          ),
          const SizedBox(height: DdSpacing.xs),
        ],
        if (installed && !running) ...[
          DdButton(
            key: const ValueKey<String>('openvas-start'),
            label: 'Levantar y publicar',
            icon: Icons.play_arrow,
            onPressed: busy ? null : cubit.start,
          ),
          const SizedBox(height: DdSpacing.xs),
        ],
        if (running) ...[
          DdButton(
            key: const ValueKey<String>('openvas-stop'),
            label: 'Detener',
            icon: Icons.stop,
            danger: true,
            onPressed: busy ? null : cubit.stop,
          ),
          const SizedBox(height: DdSpacing.xs),
        ],
        DdButton(
          key: const ValueKey<String>('openvas-discover'),
          label: 'Escanear servidores en LAN',
          icon: Icons.lan_outlined,
          onPressed: busy ? null : cubit.discover,
        ),
        if (running) ...[
          const SizedBox(height: DdSpacing.xs),
          DdButton(
            key: const ValueKey<String>('openvas-use-local'),
            label: 'Usar este equipo',
            icon: Icons.computer,
            onPressed: busy ? null : cubit.useLocal,
          ),
        ],
        if (endpoint != null) ...[
          const SizedBox(height: DdSpacing.xs),
          DdButton(
            key: const ValueKey<String>('openvas-clear-endpoint'),
            label: 'Olvidar servidor',
            icon: Icons.delete_outline,
            onPressed: busy ? null : cubit.clearEndpoint,
          ),
        ],
        if (busy) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdProgress(label: 'Trabajando…'),
        ],
        const SizedBox(height: DdSpacing.sm),
        DdPanel(
          title: 'Servidores',
          child: state.servers.isEmpty
              ? const DdText(
                  'Todavía no buscaste servidores.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final server in state.servers) ...[
                      DdButton(
                        key: ValueKey<String>(
                          'openvas-server-${server.host}-${server.port}',
                        ),
                        label: _serverLabel(server),
                        icon: Icons.dns_outlined,
                        selected: _isSelected(server, endpoint),
                        onPressed: busy ? null : () => cubit.useServer(server),
                      ),
                      const SizedBox(height: DdSpacing.xs),
                    ],
                  ],
                ),
        ),
        if (state.logLines.isNotEmpty) ...[
          const SizedBox(height: DdSpacing.sm),
          DdPanel(
            title: 'Registro de instalación',
            padding: const EdgeInsets.all(DdSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final line in _visibleLogLines())
                  DdText(
                    line,
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  List<String> _visibleLogLines() {
    const limit = OpenVasSettingsState.maxLogLines;
    if (state.logLines.length <= limit) return state.logLines;
    return state.logLines.sublist(state.logLines.length - limit);
  }

  static (Color, String) _status(OpenVasRuntimeSnapshot? snapshot) {
    if (snapshot == null) {
      return (AppColors.danger, 'OpenVAS no instalado');
    }
    if (snapshot.isRunning) {
      return (AppColors.success, 'OpenVAS corriendo');
    }
    if (snapshot.isInstalled) {
      return (AppColors.warning, 'OpenVAS detenido');
    }
    return (AppColors.danger, 'OpenVAS no instalado');
  }

  static bool _isSelected(GvmServer server, OpenVasEndpoint? endpoint) {
    return endpoint != null &&
        endpoint.host == server.host &&
        endpoint.port == server.port;
  }

  static String _serverLabel(GvmServer server) {
    final parts = <String>['${server.host}:${server.port}'];
    final version = server.health?.version;
    if (version != null && version.isNotEmpty) parts.add('v$version');
    final latency = server.latencyMs;
    if (latency != null) parts.add('${latency}ms');
    return parts.join(' · ');
  }

  static String _endpointLabel(OpenVasEndpoint? endpoint) {
    if (endpoint == null) return 'Sin servidor seleccionado';
    final mode = endpoint.mode == GvmServerMode.local ? 'local' : 'LAN';
    return '${endpoint.host}:${endpoint.port} · $mode';
  }
}

class _RequirementRow extends StatelessWidget {
  const _RequirementRow({required this.requirement});

  final OpenVasRequirement requirement;

  @override
  Widget build(BuildContext context) {
    final color = switch (requirement.level) {
      OpenVasRequirementLevel.ok => AppColors.success,
      OpenVasRequirementLevel.warn => AppColors.warning,
      OpenVasRequirementLevel.block => AppColors.danger,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdStatusIndicator(color: color, label: requirement.label),
          Padding(
            padding: const EdgeInsets.only(left: 20),
            child: DdText(
              requirement.detail,
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
