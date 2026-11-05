import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_qr_code.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/cubit/hotspot_cubit.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/cubit/hotspot_state.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';

/// Own WiFi hotspot panel: credentials, QR and runtime switches.
///
/// The operator can join the private field network without a keyboard. Every
/// action goes through [HotspotCubit]; the widget never talks to a service.
final class HotspotPanel extends StatefulWidget {
  const HotspotPanel({super.key, this.cubit, this.embedded = false});

  final HotspotCubit? cubit;

  /// When true the panel is rendered bare (no [DdScrollArea]) so it can be
  /// embedded inside another scroll area without nesting scrolls.
  final bool embedded;

  @override
  State<HotspotPanel> createState() => _HotspotPanelState();
}

class _HotspotPanelState extends State<HotspotPanel> {
  static const String _sshUser = 'pi';

  late final bool _ownsCubit = widget.cubit == null;
  late final HotspotCubit _cubit =
      widget.cubit ?? IoCManager.get<HotspotCubit>();
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.load();
    });
  }

  @override
  void dispose() {
    if (_ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HotspotCubit, HotspotState>(
      bloc: _cubit,
      builder: (context, state) {
        final view = _HotspotView(
          state: state,
          cubit: _cubit,
          showPassword: _showPassword,
          onShowPasswordChanged: (value) =>
              setState(() => _showPassword = value),
          onRegenerate: _confirmRegenerate,
          onExpandQr: _showLargeQr,
          sshUser: _sshUser,
        );
        if (widget.embedded) return view;
        return DdScrollArea(
          key: const ValueKey<String>('hotspot-panel'),
          child: DdPanel(title: 'Red WiFi propia', child: view),
        );
      },
    );
  }

  Future<void> _confirmRegenerate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const DdText('Regenerar credenciales'),
        content: const DdText(
          'Se generarán un nuevo SSID y contraseña. Los equipos conectados '
          'deberán volver a unirse a la red.',
        ),
        actions: [
          SizedBox(
            width: 140,
            child: DdButton(
              key: const ValueKey<String>('hotspot-regenerate-cancel'),
              label: 'Cancelar',
              dense: true,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ),
          SizedBox(
            width: 140,
            child: DdButton(
              key: const ValueKey<String>('hotspot-regenerate-confirm'),
              label: 'Regenerar',
              dense: true,
              danger: true,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _cubit.regenerate();
    }
  }

  Future<void> _showLargeQr() async {
    final status = _cubit.state.status!;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: AppColors.background,
        child: DdScrollArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const DdText(
                'Código QR de la red',
                variant: DdTextVariant.heading,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: DdSpacing.md),
              Center(
                child: DdQrCode(
                  key: const ValueKey<String>('hotspot-qr-large'),
                  data: status.config.wifiQrPayload,
                  size: 280,
                  semanticLabel: 'QR para unirse a ${status.config.ssid}',
                ),
              ),
              const SizedBox(height: DdSpacing.md),
              DdButton(
                label: 'Cerrar',
                icon: Icons.close,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HotspotView extends StatelessWidget {
  const _HotspotView({
    required this.state,
    required this.cubit,
    required this.showPassword,
    required this.onShowPasswordChanged,
    required this.onRegenerate,
    required this.onExpandQr,
    required this.sshUser,
  });

  final HotspotState state;
  final HotspotCubit cubit;
  final bool showPassword;
  final ValueChanged<bool> onShowPasswordChanged;
  final VoidCallback onRegenerate;
  final VoidCallback onExpandQr;
  final String sshUser;

  @override
  Widget build(BuildContext context) {
    final status = state.status;
    final config = status?.config ?? const HotspotConfig();
    final waitingFirstStatus = state.isLoading && status == null;
    final busy = state.isLoading || state.isBusy || status == null;
    final canEnable = !busy && config.hasCredentials;
    final (statusColor, statusLabel) = _status();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (waitingFirstStatus)
          const DdProgress(label: 'Leyendo estado…')
        else
          DdStatusIndicator(color: statusColor, label: statusLabel),
        const SizedBox(height: DdSpacing.sm),
        if (status != null && !config.hasCredentials) ...[
          const DdAlert(
            message:
                'Generá credenciales con «Regenerar credenciales» antes de '
                'activar la red.',
          ),
          const SizedBox(height: DdSpacing.sm),
        ],
        DdSwitch(
          key: const ValueKey<String>('hotspot-enabled'),
          label: 'Activar red',
          subtitle: 'Levanta el punto de acceso bajo demanda.',
          value: status?.running ?? false,
          onChanged: canEnable ? cubit.toggleEnabled : null,
        ),
        DdSwitch(
          key: const ValueKey<String>('hotspot-hidden'),
          label: 'Ocultar SSID',
          subtitle: 'La red no se anuncia en el escaneo.',
          value: config.hidden,
          onChanged: busy ? null : cubit.toggleHidden,
        ),
        const SizedBox(height: DdSpacing.sm),
        if (status != null) ...[
          DdInfoRow(
            label: 'SSID',
            value: config.ssid.isEmpty ? 'Sin configurar' : config.ssid,
            mono: true,
          ),
          DdSwitch(
            key: const ValueKey<String>('hotspot-show-password'),
            label: 'Mostrar contraseña',
            value: showPassword,
            onChanged: onShowPasswordChanged,
          ),
          DdInfoRow(
            label: 'Contraseña',
            value: _passwordLabel(config),
            mono: true,
          ),
          DdInfoRow(label: 'Host', value: config.ipAddress),
          DdInfoRow(
            label: 'SSH',
            value: 'ssh $sshUser@${config.ipAddress}',
            mono: true,
          ),
          if (!status.hasSsh) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdAlert(
              message:
                  'SSH no está activo. Actívalo desde el kiosco para '
                  'acceder por SSH a la red propia.',
            ),
          ],
          const SizedBox(height: DdSpacing.md),
          Center(
            child: DdQrCode(
              key: const ValueKey<String>('hotspot-qr'),
              data: config.wifiQrPayload,
              size: 180,
              semanticLabel: 'QR para unirse a ${config.ssid}',
            ),
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Escanea para unirte a la red',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: DdSpacing.md),
          DdButton(
            key: const ValueKey<String>('hotspot-qr-expand'),
            label: 'Ampliar QR',
            icon: Icons.qr_code_2,
            dense: true,
            onPressed: onExpandQr,
          ),
        ],
        const SizedBox(height: DdSpacing.sm),
        DdButton(
          key: const ValueKey<String>('hotspot-regenerate'),
          label: 'Regenerar credenciales',
          icon: Icons.autorenew,
          dense: true,
          onPressed: busy ? null : onRegenerate,
        ),
        if (state.error != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(
            message: state.error!.message,
            onRetry: state.isBusy ? null : cubit.load,
          ),
        ],
      ],
    );
  }

  String _passwordLabel(HotspotConfig config) {
    if (config.password.isEmpty) return 'Sin configurar';
    return showPassword ? config.password : '••••••••';
  }

  (Color, String) _status() {
    if (state.isBusy) return (AppColors.warning, 'Aplicando…');
    if (state.isRunning) return (AppColors.success, 'Activa');
    return (AppColors.textSecondary, 'Detenida');
  }
}
