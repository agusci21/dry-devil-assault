import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_qr_code.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/cubit/remote_access_cubit.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/cubit/remote_access_state.dart';

/// Remote API section of Settings.
///
/// Exposes the WiFi control API switches, the reachable URL and the bearer
/// token without a keyboard. Every action goes through [RemoteAccessCubit]; the
/// widget never talks to a service directly. The Settings panel already owns
/// the scroll area, so the section is a plain [Column] inside the expansion.
final class RemoteAccessSection extends StatefulWidget {
  const RemoteAccessSection({super.key, this.cubit});

  final RemoteAccessCubit? cubit;

  @override
  State<RemoteAccessSection> createState() => _RemoteAccessSectionState();
}

class _RemoteAccessSectionState extends State<RemoteAccessSection> {
  late final bool _ownsCubit = widget.cubit == null;
  late final RemoteAccessCubit _cubit =
      widget.cubit ?? IoCManager.get<RemoteAccessCubit>();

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
    return BlocBuilder<RemoteAccessCubit, RemoteAccessState>(
      bloc: _cubit,
      builder: (context, state) =>
          _RemoteAccessView(state: state, cubit: _cubit),
    );
  }
}

class _RemoteAccessView extends StatelessWidget {
  const _RemoteAccessView({required this.state, required this.cubit});

  /// Address the operator can type into the phone.
  final RemoteAccessState state;
  final RemoteAccessCubit cubit;

  @override
  Widget build(BuildContext context) {
    final waitingFirstStatus = state.isLoading && state.status == null;
    final disabled = state.isLoading || state.isBusy;
    final (statusColor, statusLabel) = _status();

    return DdExpansionPanel(
      title: 'API por WiFi',
      subtitle: 'Exponer o no la API en la red local',
      icon: Icons.wifi_tethering,
      titleColor: statusColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (waitingFirstStatus)
            const DdProgress(label: 'Leyendo estado…')
          else
            DdStatusIndicator(color: statusColor, label: statusLabel),
          const SizedBox(height: DdSpacing.sm),
          DdInfoRow(label: 'URL', value: _url()),
          DdInfoRow(label: 'Token', value: _maskedToken(), mono: true),
          const SizedBox(height: DdSpacing.sm),
          Center(
            child: DdQrCode(
              key: const ValueKey<String>('remote-access-pairing-qr'),
              data: _pairingPayload(),
              size: 120,
              semanticLabel: 'QR de emparejamiento',
            ),
          ),
          const DdText(
            'Escanéalo con la app del celular para configurar host, puerto y '
            'token.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdSwitch(
            key: const ValueKey<String>('remote-access-enabled'),
            label: 'API por WiFi',
            subtitle: 'Expone la API de control en la red del equipo.',
            value: state.config.enabled,
            onChanged: disabled ? null : cubit.toggleEnabled,
          ),
          DdSwitch(
            key: const ValueKey<String>('remote-access-https'),
            label: 'HTTPS',
            subtitle: 'Sirve la API con certificado TLS.',
            value: state.config.httpsEnabled,
            onChanged: disabled ? null : cubit.toggleHttps,
          ),
          DdSwitch(
            key: const ValueKey<String>('remote-access-auth'),
            label: 'Exigir token',
            subtitle: 'Cada petición debe presentar el token.',
            value: state.config.authEnabled,
            onChanged: disabled ? null : cubit.toggleAuth,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdButton(
            key: const ValueKey<String>('remote-access-regenerate'),
            label: 'Regenerar token',
            icon: Icons.key,
            dense: true,
            onPressed: disabled ? null : cubit.regenerateToken,
          ),
          if (state.error != null) ...[
            const SizedBox(height: DdSpacing.sm),
            DdAlert(
              message: state.error!.message,
              onRetry: state.isBusy ? null : cubit.apply,
            ),
          ],
        ],
      ),
    );
  }

  /// Scheme/host/port the operator can type into the phone.
  ///
  /// The runtime binds `0.0.0.0`, which is not a usable destination, so the
  /// resolved local address is shown. Before the listener starts, the persisted
  /// configuration provides the port and scheme.
  String _url() {
    final scheme =
        state.scheme ?? (state.config.httpsEnabled ? 'https' : 'http');
    final port =
        state.port ??
        (state.config.httpsEnabled
            ? state.config.httpsPort
            : state.config.httpPort);
    return '$scheme://${state.host}:$port';
  }

  /// Pairing URI encoded in the QR shown next to the API switches.
  ///
  /// The token is only appended when one is stored; an empty token must not
  /// produce a `token=` parameter because clients interpret its presence as
  /// bearer authentication being required.
  String _pairingPayload() {
    final https = state.scheme == null
        ? state.config.httpsEnabled
        : state.scheme == 'https';
    final port =
        state.port ?? (https ? state.config.httpsPort : state.config.httpPort);
    final payload =
        'drydevil://pair?v=1&host=${state.host}&port=$port'
        '&tls=${https ? '1' : '0'}';
    final token = state.config.token;
    if (token.trim().isEmpty) return payload;
    return '$payload&token=${Uri.encodeQueryComponent(token)}';
  }

  String _maskedToken() {
    final token = state.config.token.trim();
    if (token.isEmpty) return 'Sin token';
    final suffix = token.length <= 4
        ? token
        : token.substring(token.length - 4);
    return '••••$suffix';
  }

  (Color, String) _status() {
    if (state.isBusy) return (AppColors.warning, 'Aplicando…');
    if (state.isRunning) return (AppColors.success, 'Activa');
    return (AppColors.textSecondary, 'Detenida');
  }
}
