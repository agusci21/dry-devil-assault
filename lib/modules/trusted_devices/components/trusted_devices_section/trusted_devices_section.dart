// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/core/widgets/dd_text_field.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_cubit.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_state.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/device_details_dialog.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/pairing_panel.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/trusted_device_card.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

/// Sección de dispositivos de confianza dentro de Ajustes.
///
/// Refleja el estado del daemon (`TrustedDevicesCubit`) y delega cada acción
/// del operador en el cubit. Iniciar, confirmar y cancelar viven en el app bar;
/// el scroll lo aporta Ajustes, así que esta sección no anida otro.
final class TrustedDevicesSection extends StatefulWidget {
  const TrustedDevicesSection({super.key, this.cubit});

  final TrustedDevicesCubit? cubit;

  @override
  State<TrustedDevicesSection> createState() => _TrustedDevicesSectionState();
}

class _TrustedDevicesSectionState extends State<TrustedDevicesSection> {
  late final bool _ownsCubit = widget.cubit == null;
  late final TrustedDevicesCubit _cubit =
      widget.cubit ?? IoCManager.get<TrustedDevicesCubit>();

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

  Future<void> _showDetails(TrustedDevice device) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => DeviceDetailsDialog(
        device: device,
        onPing: (transport) {
          Navigator.of(dialogContext).pop();
          _cubit.ping(device, transport: transport);
        },
        onUnpair: () {
          Navigator.of(dialogContext).pop();
          _cubit.unpair(device);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TrustedDevicesCubit, TrustedDevicesState>(
      bloc: _cubit,
      builder: (context, state) {
        if (!state.loaded) {
          return const DdProgress(label: 'Cargando dispositivos…');
        }

        final active = state.activeSession;
        final deviceWidgets = <Widget>[];
        if (state.devices.isEmpty) {
          if (active == null) {
            deviceWidgets.add(
              const DdPanel(
                title: 'Sin dispositivos',
                child: SizedBox.shrink(),
              ),
            );
          }
        } else {
          for (var index = 0; index < state.devices.length; index++) {
            if (index > 0) {
              deviceWidgets.add(const SizedBox(height: DdSpacing.sm));
            }
            final device = state.devices[index];
            deviceWidgets.add(
              TrustedDeviceCard(
                device: device,
                onDetails: () => _showDetails(device),
                onPing: () => _cubit.ping(device),
                pinging: state.pingingDeviceId == device.id,
              ),
            );
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state.error != null) ...[
              DdAlert(message: state.error!),
              const SizedBox(height: DdSpacing.sm),
            ],
            if (state.notice != null) ...[
              DdText(state.notice!, color: AppColors.success),
              const SizedBox(height: DdSpacing.sm),
            ],
            if (state.identity != null) ...[
              _IdentityPanel(identity: state.identity!),
              const SizedBox(height: DdSpacing.sm),
            ],
            if (active != null) ...[
              if (state.pending.length > 1) ...[
                _PendingList(
                  pending: state.pending,
                  selectedId: active.pairingId,
                  onSelect: _cubit.selectPending,
                ),
                const SizedBox(height: DdSpacing.sm),
              ],
              PairingPanel(session: active, identity: state.identity),
            ] else
              _PairingForm(state: state, cubit: _cubit),
            const SizedBox(height: DdSpacing.sm),
            ...deviceWidgets,
            if (state.events.isNotEmpty) ...[
              const SizedBox(height: DdSpacing.sm),
              _ActivityPanel(events: state.events),
            ],
          ],
        );
      },
    );
  }
}

/// Identidad pública del equipo local.
final class _IdentityPanel extends StatelessWidget {
  const _IdentityPanel({required this.identity});

  final PublicIdentity identity;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      title: 'Este dispositivo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdInfoRow(label: 'Nombre', value: identity.name),
          DdInfoRow(label: 'GUID', value: identity.deviceId, mono: true),
          DdInfoRow(
            label: 'Huella',
            value: _shortFingerprint(identity.fingerprint),
            mono: true,
          ),
        ],
      ),
    );
  }
}

/// Formulario para iniciar un pareo desde este equipo.
final class _PairingForm extends StatelessWidget {
  const _PairingForm({required this.state, required this.cubit});

  final TrustedDevicesState state;
  final TrustedDevicesCubit cubit;

  @override
  Widget build(BuildContext context) {
    final http = state.transport == TrustTransport.http;

    return DdPanel(
      title: 'Vincular dispositivo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: DdButton(
                  label: 'HTTP',
                  icon: Icons.language,
                  selected: http,
                  onPressed: () => cubit.setTransport(TrustTransport.http),
                ),
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                child: DdButton(
                  label: 'Bluetooth',
                  icon: Icons.bluetooth,
                  selected: !http,
                  onPressed: null,
                ),
              ),
            ],
          ),
          if (http) ...[
            const SizedBox(height: DdSpacing.xs),
            DdText(
              'Bluetooth se habilitará en el próximo paso.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          ],
          const SizedBox(height: DdSpacing.sm),
          DdTextField(
            label: 'Dirección del par',
            hint: http ? 'IP o host' : 'MAC Bluetooth',
            initialValue: state.peerAddress,
            selectAllOnFocus: true,
            onChanged: cubit.setPeerAddress,
          ),
          if (http) ...[
            const SizedBox(height: DdSpacing.sm),
            DdTextField(
              label: 'Puerto',
              hint: '8768',
              initialValue: state.peerPort > 0 ? '${state.peerPort}' : '',
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
              ],
              onChanged: (value) => cubit.setPeerPort(int.tryParse(value) ?? 0),
            ),
          ],
          const SizedBox(height: DdSpacing.xs),
          DdText(
            http
                ? 'El otro equipo debe escuchar en esa IP y puerto.'
                : 'Usá la MAC del adaptador Bluetooth del otro equipo.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

/// Lista compacta para elegir entre varias solicitudes recibidas.
final class _PendingList extends StatelessWidget {
  const _PendingList({
    required this.pending,
    required this.selectedId,
    required this.onSelect,
  });

  final List<PairingSessionView> pending;
  final String selectedId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      title: 'Solicitudes pendientes',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < pending.length; index++) ...[
            if (index > 0) const SizedBox(height: DdSpacing.xs),
            DdButton(
              label:
                  '${pending[index].peerName} · '
                  '${_shortGuid(pending[index].peerDeviceId)}',
              icon: Icons.person_outline,
              dense: true,
              selected: pending[index].pairingId == selectedId,
              onPressed: () => onSelect(pending[index].pairingId),
            ),
          ],
        ],
      ),
    );
  }
}

/// Últimos eventos del ciclo de vida de confianza.
final class _ActivityPanel extends StatelessWidget {
  const _ActivityPanel({required this.events});

  final List<TrustEvent> events;

  @override
  Widget build(BuildContext context) {
    final recent = events.take(6).toList(growable: false);
    return DdPanel(
      title: 'Actividad',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < recent.length; index++) ...[
            if (index > 0) const SizedBox(height: DdSpacing.xs),
            _EventRow(event: recent[index]),
          ],
        ],
      ),
    );
  }
}

final class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final TrustEvent event;

  @override
  Widget build(BuildContext context) {
    final color = event.transport == PairingTransport.http
        ? AppColors.trustHttp
        : AppColors.trustBluetooth;
    final label = event.message.isNotEmpty
        ? event.message
        : _kindLabel(event.kind);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: _TransportBullet(color: color),
        ),
        const SizedBox(width: DdSpacing.xs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              DdText(
                label,
                variant: DdTextVariant.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              DdText(
                '${event.deviceName} · ${_hhmm(event.at)}',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Punto de color que identifica el transporte del evento.
final class _TransportBullet extends StatelessWidget {
  const _TransportBullet({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

String _kindLabel(TrustEventKind kind) => switch (kind) {
  TrustEventKind.pingSent => 'Ping enviado',
  TrustEventKind.pongReceived => 'Pong recibido',
  TrustEventKind.pingReceived => 'Ping recibido',
  TrustEventKind.pongSent => 'Pong enviado',
  TrustEventKind.paired => 'Vinculado',
  TrustEventKind.unpaired => 'Desparejado',
  TrustEventKind.error => 'Error',
};

String _hhmm(DateTime at) {
  final local = at.toLocal();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

String _shortGuid(String value) {
  if (value.length <= 14) {
    return value;
  }
  return '${value.substring(0, 8)}…${value.substring(value.length - 4)}';
}

String _shortFingerprint(String fingerprint) {
  if (fingerprint.length <= 20) {
    return fingerprint;
  }
  return '${fingerprint.substring(0, 16)}…'
      '${fingerprint.substring(fingerprint.length - 4)}';
}
