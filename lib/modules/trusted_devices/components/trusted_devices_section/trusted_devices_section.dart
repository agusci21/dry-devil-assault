// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_cubit.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_state.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/device_details_dialog.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/pairing_panel.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/revoke_device_dialog.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/trusted_device_card.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Sección de dispositivos de confianza dentro de Ajustes.
///
/// Renderiza la vista previa de vinculación y la lista en memoria; cada
/// intención del operador se delega en [TrustedDevicesCubit]. Las acciones de
/// vincular/cancelar viven en el app bar, y el scroll lo aporta Ajustes.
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
      builder: (_) => DeviceDetailsDialog(device: device),
    );
  }

  Future<void> _confirmRevoke(TrustedDevice device) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => RevokeDeviceDialog(
        label: device.label,
        onConfirm: () => Navigator.of(dialogContext).pop(true),
      ),
    );
    if (confirmed == true && mounted) {
      _cubit.revoke(device.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TrustedDevicesCubit, TrustedDevicesState>(
      bloc: _cubit,
      builder: (context, state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state.notice != null) ...[
              DdText(state.notice!, color: AppColors.success),
              const SizedBox(height: DdSpacing.sm),
            ],
            if (state.pairingActive)
              PairingPanel(
                state: state,
                onTransport: _cubit.setTransport,
                onLocalConfirmed: _cubit.setLocalConfirmed,
                onRemoteConfirmed: _cubit.setRemoteConfirmed,
              )
            else if (state.devices.isEmpty)
              const DdPanel(
                title: 'Sin dispositivos',
                child: DdText(
                  'Todavía no hay equipos vinculados.',
                  variant: DdTextVariant.body,
                ),
              )
            else
              for (var index = 0; index < state.devices.length; index++) ...[
                if (index > 0) const SizedBox(height: DdSpacing.sm),
                TrustedDeviceCard(
                  device: state.devices[index],
                  onDetails: () => _showDetails(state.devices[index]),
                  onRevoke: () => _confirmRevoke(state.devices[index]),
                ),
              ],
          ],
        );
      },
    );
  }
}
