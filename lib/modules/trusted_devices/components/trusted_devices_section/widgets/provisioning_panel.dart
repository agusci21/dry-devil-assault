// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_cubit.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_state.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/provisioning_approval_dialog.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_transport_info.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// Panel de estado y aprobación del aprovisionamiento WiFi/BT.
///
/// El pedido saliente se consulta y aplica solo desde el cubit; acá solo se
/// muestra el progreso y se ofrecen las acciones del peer que debe aprobar.
final class ProvisioningPanel extends StatelessWidget {
  const ProvisioningPanel({
    super.key,
    required this.state,
    required this.cubit,
  });

  final TrustedDevicesState state;
  final TrustedDevicesCubit cubit;

  @override
  Widget build(BuildContext context) {
    final outgoing = state.provisioningOutgoing;
    final apply = state.provisioningApply;
    final pending = state.provisioningPending;
    if (outgoing == null && apply == null && pending.isEmpty) {
      return const SizedBox.shrink();
    }

    return DdPanel(
      title: 'Aprovisionamiento',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (outgoing != null) ...[
            DdInfoRow(label: 'Pedido a', value: outgoing.deviceName),
            DdInfoRow(label: 'Servicios', value: _kindsLabel(outgoing.kinds)),
            DdText(
              _outgoingLabel(apply),
              variant: DdTextVariant.caption,
              color: _outgoingColor(apply),
            ),
            if (state.provisioningPaused) ...[
              const SizedBox(height: DdSpacing.xs),
              DdButton(
                label: 'Reintentar aplicación',
                icon: Icons.refresh,
                dense: true,
                onPressed: cubit.retryProvisioning,
              ),
            ],
          ],
          if (outgoing == null && apply != null) ...[
            DdText(
              _applyMessage(apply),
              color: apply.state == ProvisioningApplyState.applied
                  ? AppColors.success
                  : apply.state == ProvisioningApplyState.rejected
                  ? AppColors.warning
                  : AppColors.danger,
            ),
          ],
          for (final item in pending) ...[
            if (outgoing != null || apply != null || item != pending.first)
              const SizedBox(height: DdSpacing.sm),
            _PendingProvisioningCard(
              pending: item,
              cubit: cubit,
              transportInfo: state.transportInfo,
            ),
          ],
        ],
      ),
    );
  }

  String _outgoingLabel(ProvisioningApplyView? apply) {
    if (apply == null) return 'Esperando que el otro equipo apruebe…';
    return switch (apply.state) {
      ProvisioningApplyState.pending => 'Esperando que el otro equipo apruebe…',
      ProvisioningApplyState.applied => 'Aplicado. El pareo quedó completo.',
      ProvisioningApplyState.rejected => 'El otro equipo rechazó el pedido.',
      ProvisioningApplyState.expired => 'El pedido expiró.',
    };
  }

  Color _outgoingColor(ProvisioningApplyView? apply) {
    if (apply == null || apply.state == ProvisioningApplyState.pending) {
      return AppColors.textSecondary;
    }
    return switch (apply.state) {
      ProvisioningApplyState.applied => AppColors.success,
      ProvisioningApplyState.rejected => AppColors.warning,
      ProvisioningApplyState.expired => AppColors.danger,
      ProvisioningApplyState.pending => AppColors.textSecondary,
    };
  }

  String _applyMessage(ProvisioningApplyView apply) {
    return switch (apply.state) {
      ProvisioningApplyState.applied => 'Aprovisionamiento aplicado.',
      ProvisioningApplyState.rejected => 'El pedido fue rechazado.',
      ProvisioningApplyState.expired => 'El pedido expiró.',
      ProvisioningApplyState.pending => 'Aprovisionamiento pendiente.',
    };
  }

  String _kindsLabel(List<ProvisioningKind> kinds) => kinds
      .map((kind) => kind == ProvisioningKind.wifi ? 'WiFi' : 'Bluetooth')
      .join(' + ');
}

final class _PendingProvisioningCard extends StatelessWidget {
  const _PendingProvisioningCard({
    required this.pending,
    required this.cubit,
    required this.transportInfo,
  });

  final ProvisioningPendingView pending;
  final TrustedDevicesCubit cubit;
  final TrustTransportInfo? transportInfo;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const DdText('Pedido entrante', variant: DdTextVariant.label),
        const SizedBox(height: DdSpacing.xs),
        DdInfoRow(label: 'Equipo', value: pending.deviceName),
        DdInfoRow(
          label: 'Servicios',
          value: pending.kinds
              .map(
                (kind) => kind == ProvisioningKind.wifi ? 'WiFi' : 'Bluetooth',
              )
              .join(' + '),
        ),
        DdInfoRow(
          label: 'Transporte',
          value: pending.transport.wireName == 'bt' ? 'Bluetooth' : 'HTTP',
        ),
        DdInfoRow(
          label: 'Vence',
          value: Format.compactDateTime(pending.expiresAt),
        ),
        const SizedBox(height: DdSpacing.xs),
        Row(
          children: [
            Expanded(
              child: DdButton(
                label: 'Aprobar',
                icon: Icons.verified_user,
                dense: true,
                selected: true,
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => ProvisioningApprovalDialog(
                    pending: pending,
                    transportInfo: transportInfo,
                    cubit: cubit,
                  ),
                ),
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
            Expanded(
              child: DdButton(
                label: 'Rechazar',
                icon: Icons.close,
                dense: true,
                danger: true,
                onPressed: () => cubit.rejectProvisioning(pending),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
