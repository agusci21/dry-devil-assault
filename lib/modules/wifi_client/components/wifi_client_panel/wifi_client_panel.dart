import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/core/widgets/dd_text_field.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/wifi_client/components/wifi_client_panel/cubit/wifi_client_cubit.dart';
import 'package:dry_devil/modules/wifi_client/components/wifi_client_panel/cubit/wifi_client_state.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_error_codes.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_network.dart';

/// Client WiFi panel: scan, join and forget networks from the Home dashboard.
///
/// It is a collapsed [DdExpansionPanel] by default so the dashboard stays
/// quiet on the 480x320 LCD. Opening it triggers the first scan; scanning
/// again, disconnecting and forgetting are icon-only actions. Picking an
/// unknown secured network asks for the passphrase in a dialog; a network
/// NetworkManager already knows joins without asking.
///
/// Layout and interaction decisions: `docs/features/wifi-client/lessons.md` §2.
final class WifiClientPanel extends StatefulWidget {
  const WifiClientPanel({super.key, this.cubit, this.embedded = true});

  final WifiClientCubit? cubit;

  /// When true the panel is rendered bare (no [DdScrollArea]) so it can be
  /// embedded inside another scroll area without nesting scrolls.
  final bool embedded;

  @override
  State<WifiClientPanel> createState() => _WifiClientPanelState();
}

class _WifiClientPanelState extends State<WifiClientPanel> {
  late final bool _ownsCubit = widget.cubit == null;
  late final WifiClientCubit _cubit =
      widget.cubit ?? IoCManager.get<WifiClientCubit>();

  /// The first scan is deferred until the panel is opened.
  bool _loaded = false;

  /// Mirrors [DdExpansionPanel]; the header actions only show when open.
  bool _expanded = false;

  @override
  void dispose() {
    if (_ownsCubit) _cubit.close();
    super.dispose();
  }

  void _handleExpansion(bool expanded) {
    if (expanded) _loadOnce(expanded);
    if (mounted) setState(() => _expanded = expanded);
  }

  void _loadOnce(bool expanded) {
    if (!expanded || _loaded) return;
    _loaded = true;
    _cubit.initialize();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WifiClientCubit, WifiClientState>(
      bloc: _cubit,
      builder: (context, state) {
        final panel = DdExpansionPanel(
          title: 'Redes WiFi',
          subtitle: _subtitle(state),
          icon: Icons.wifi,
          actions: _expanded ? _headerActions(state) : null,
          onExpansionChanged: _handleExpansion,
          child: _content(state),
        );
        if (widget.embedded) return panel;
        return DdScrollArea(
          key: const ValueKey<String>('wifi-client-panel'),
          child: panel,
        );
      },
    );
  }

  Widget _headerActions(WifiClientState state) {
    final busy = state.isLoading || state.isBusy;
    final connected = state.status?.connected ?? false;
    // The wrapper swallows taps on a disabled action so they do not toggle the
    // panel; an enabled button still wins the gesture arena.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: 'Buscar redes',
            child: DdIconButton(
              key: const ValueKey<String>('wifi-client-scan'),
              icon: Icons.wifi_find,
              size: 40,
              onPressed: busy ? null : _cubit.refresh,
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Semantics(
            button: true,
            label: 'Desconectar',
            child: DdIconButton(
              key: const ValueKey<String>('wifi-client-disconnect'),
              icon: Icons.link_off,
              size: 40,
              danger: true,
              onPressed: busy || !connected ? null : _cubit.disconnect,
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(WifiClientState state) {
    final busy = state.isLoading || state.isBusy;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state.error != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(message: _errorMessage(state.error!)),
        ],
        if (busy) ...[
          const SizedBox(height: DdSpacing.sm),
          DdProgress(label: state.isBusy ? 'Aplicando…' : 'Buscando redes…'),
        ],
        if (!busy && state.networks.isEmpty && state.status != null) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdText('Sin redes visibles.', color: AppColors.textSecondary),
        ],
        for (final network in state.networks) ...[
          const SizedBox(height: DdSpacing.xs),
          _networkRow(network, busy: busy),
        ],
      ],
    );
  }

  Widget _networkRow(WifiNetwork network, {required bool busy}) {
    final connected = network.inUse;
    return Material(
      key: ValueKey<String>('wifi-client-network-${network.bssid}'),
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: busy ? null : () => _join(network),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DdSpacing.sm,
            vertical: DdSpacing.xs,
          ),
          child: Row(
            children: [
              Icon(
                Icons.wifi,
                size: 20,
                color: connected ? AppColors.success : AppColors.textSecondary,
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DdText(
                      network.ssid.isEmpty ? 'Oculta' : network.ssid,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    DdText(
                      '${network.signal}% · '
                      '${network.isOpen ? 'abierta' : network.security}',
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (network.saved) ...[
                const SizedBox(width: DdSpacing.xs),
                Semantics(
                  button: true,
                  label: 'Olvidar ${network.ssid}',
                  child: InkWell(
                    key: ValueKey<String>(
                      'wifi-client-forget-${network.bssid}',
                    ),
                    onTap: busy ? null : () => _cubit.forget(network.ssid),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(9),
                      child: Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: busy
                            ? AppColors.textSecondary.withValues(alpha: 0.5)
                            : AppColors.danger,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String? _subtitle(WifiClientState state) {
    final status = state.status;
    if (status == null) return null;
    if (!status.connected) return 'Sin conexión';
    final ssid = status.ssid;
    return ssid == null || ssid.isEmpty ? 'Conectado' : 'Conectado a $ssid';
  }

  /// Known or open networks join directly; anything else asks for the key.
  ///
  /// A saved profile can still need the key: when the app runs as root, the
  /// PSK stored in the desktop user's keyring is unreachable, so NetworkManager
  /// reports `secrets_required`. In that case the panel asks once and retries.
  Future<void> _join(WifiNetwork network) async {
    if (network.inUse) return;
    if (!network.needsPassphrase) {
      final error = await _cubit.connect(ssid: network.ssid, password: null);
      if (error?.code != WifiErrorCodes.secretsRequired) return;
      _cubit.clearError();
      final password = await _askPassword(
        network,
        reason: 'NetworkManager no pudo usar la clave guardada.',
      );
      if (password == null || password.isEmpty) return;
      await _cubit.connect(ssid: network.ssid, password: password);
      return;
    }
    final password = await _askPassword(network);
    if (password == null || password.isEmpty) return;
    await _cubit.connect(ssid: network.ssid, password: password);
  }

  Future<String?> _askPassword(WifiNetwork network, {String? reason}) {
    var password = '';
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              scrollable: true,
              title: DdText(
                'Clave de ${network.ssid}',
                variant: DdTextVariant.heading,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              content: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (reason != null) ...[
                      DdText(
                        reason,
                        variant: DdTextVariant.caption,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(height: DdSpacing.sm),
                    ],
                    DdTextField(
                      label: 'Contraseña',
                      hint: 'Clave de la red',
                      obscureText: true,
                      autofocus: true,
                      onChanged: (value) =>
                          setDialogState(() => password = value),
                    ),
                    const SizedBox(height: DdSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: DdButton(
                            label: 'Cancelar',
                            onPressed: () => Navigator.of(dialogContext).pop(),
                          ),
                        ),
                        const SizedBox(width: DdSpacing.sm),
                        Expanded(
                          child: DdButton(
                            label: 'Conectar',
                            selected: true,
                            onPressed: password.isEmpty
                                ? null
                                : () =>
                                      Navigator.of(dialogContext).pop(password),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Maps the normalized error to an operator-facing sentence.
  ///
  /// Infrastructure details (`CouldNotExecute.details`, exception text) never
  /// reach the screen.
  String _errorMessage(AppError error) {
    return switch (error) {
      NotFound() => 'No se encontró la red o el perfil guardado.',
      InvalidOperation(:final code)
          when code == ConnectWifiNetworkUseCase.monitorModeActiveCode =>
        'Hay una captura en modo monitor activa. Detenela antes de conectar.',
      InvalidOperation() => 'La operación no es válida en este estado.',
      CouldNotExecute(:final code)
          when code == WifiErrorCodes.secretsRequired =>
        'NetworkManager no pudo usar la clave guardada. Escribí la contraseña.',
      CouldNotExecute() => 'No se pudo completar la operación WiFi.',
      GenericError() => 'No se pudo completar la operación WiFi.',
      UnexpectedError() => 'No se pudo completar la operación WiFi.',
    };
  }
}
