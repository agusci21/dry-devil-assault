import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_cubit.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_state.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';

/// Field-functions section of Settings → Remote control.
///
/// Exposes the installed `dry-devil-*` scripts without a keyboard: prepare the
/// device, toggle each function, open a pairing window and power the device
/// off. Every action is delegated to [FieldControlCubit]; the widget never
/// talks to a service directly. The Settings panel already provides the scroll
/// area, so the section is a plain [Column].
final class FieldControlSection extends StatefulWidget {
  const FieldControlSection({super.key, this.cubit});

  final FieldControlCubit? cubit;

  @override
  State<FieldControlSection> createState() => _FieldControlSectionState();
}

class _FieldControlSectionState extends State<FieldControlSection> {
  late final bool _ownsCubit = widget.cubit == null;
  late final FieldControlCubit _cubit =
      widget.cubit ?? IoCManager.get<FieldControlCubit>();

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
    return BlocBuilder<FieldControlCubit, FieldControlState>(
      bloc: _cubit,
      builder: (context, state) =>
          _FieldControlView(state: state, cubit: _cubit),
    );
  }
}

class _FieldControlView extends StatelessWidget {
  const _FieldControlView({required this.state, required this.cubit});

  final FieldControlState state;
  final FieldControlCubit cubit;

  bool get _disabled => state.isBusy || state.isLoading;

  @override
  Widget build(BuildContext context) {
    final waitingFirstStatus = state.isLoading && state.statuses.isEmpty;
    final pairing = state.statusOf(FieldService.pairing);
    final pairingRemaining = pairing?.remainingSeconds ?? 0;
    final pairingActive = (pairing?.active ?? false) || pairingRemaining > 0;

    return DdPanel(
      title: 'Funciones de campo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (waitingFirstStatus)
            const DdProgress(label: 'Leyendo estado…')
          else
            DdStatusIndicator(
              color: state.isPrepared ? AppColors.success : AppColors.warning,
              label: state.isPrepared ? 'Equipo preparado' : 'Pendiente',
            ),
          const SizedBox(height: DdSpacing.sm),
          DdButton(
            key: const ValueKey<String>('field-control-prepare'),
            label: 'Preparar para campo',
            icon: Icons.build,
            onPressed: _disabled ? null : cubit.prepare,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdSwitch(
            key: const ValueKey<String>('field-control-bluetooth'),
            label: 'Bluetooth',
            subtitle: 'Adaptador encendido y pareable.',
            value: state.statusOf(FieldService.bluetooth)?.active ?? false,
            onChanged: _canToggle(FieldService.bluetooth)
                ? (value) => cubit.toggle(FieldService.bluetooth, value)
                : null,
          ),
          DdSwitch(
            key: const ValueKey<String>('field-control-terminal'),
            label: 'Terminal por Bluetooth',
            subtitle: 'Shell y operaciones por RFCOMM.',
            value: state.statusOf(FieldService.terminal)?.active ?? false,
            onChanged: _canToggle(FieldService.terminal)
                ? (value) => cubit.toggle(FieldService.terminal, value)
                : null,
          ),
          DdSwitch(
            key: const ValueKey<String>('field-control-control'),
            label: 'Servidor de control',
            subtitle: 'Servidor headless para Bluetooth.',
            value: state.statusOf(FieldService.control)?.active ?? false,
            onChanged: _canToggle(FieldService.control)
                ? (value) => cubit.toggle(FieldService.control, value)
                : null,
          ),
          DdSwitch(
            key: const ValueKey<String>('field-control-kiosk'),
            label: 'Iniciar con el sistema',
            subtitle: 'Kiosco y app al arrancar.',
            value: state.statusOf(FieldService.kiosk)?.enabled ?? false,
            onChanged: _canToggle(FieldService.kiosk)
                ? (value) => cubit.toggle(FieldService.kiosk, value)
                : null,
          ),
          DdSwitch(
            key: const ValueKey<String>('field-control-display'),
            label: 'Usar pantalla',
            subtitle: 'Si no se usa, se apaga la pantalla.',
            value: state.statusOf(FieldService.display)?.active ?? false,
            onChanged: _canToggle(FieldService.display)
                ? cubit.setDisplay
                : null,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdButton(
            key: const ValueKey<String>('field-control-pairing'),
            label: 'Modo pareo (120 s)',
            icon: Icons.bluetooth_searching,
            dense: true,
            onPressed: _disabled ? null : () => cubit.startPairing(),
          ),
          if (pairingActive) ...[
            const SizedBox(height: DdSpacing.xs),
            DdInfoRow(label: 'Pareo', value: '${pairingRemaining}s restantes'),
          ],
          const SizedBox(height: DdSpacing.md),
          Row(
            children: [
              Expanded(
                child: DdButton(
                  key: const ValueKey<String>('field-control-poweroff'),
                  label: 'Apagar',
                  icon: Icons.power_settings_new,
                  dense: true,
                  danger: true,
                  onPressed: _disabled
                      ? null
                      : () => _confirmPower(context, FieldPowerAction.poweroff),
                ),
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                child: DdButton(
                  key: const ValueKey<String>('field-control-reboot'),
                  label: 'Reiniciar',
                  icon: Icons.restart_alt,
                  dense: true,
                  onPressed: _disabled
                      ? null
                      : () => _confirmPower(context, FieldPowerAction.reboot),
                ),
              ),
            ],
          ),
          if (!state.isAnyInstalled && !state.isLoading) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdAlert(
              message:
                  'Los scripts de campo no están instalados. '
                  'Actualizá el paquete .deb.',
            ),
          ],
          if (state.error != null) ...[
            const SizedBox(height: DdSpacing.sm),
            DdAlert(
              message: state.error!.message,
              onRetry: state.isBusy ? null : cubit.load,
            ),
          ],
        ],
      ),
    );
  }

  bool _canToggle(FieldService service) {
    return (state.statusOf(service)?.installed ?? false) && !_disabled;
  }

  Future<void> _confirmPower(
    BuildContext context,
    FieldPowerAction action,
  ) async {
    final isPowerOff = action == FieldPowerAction.poweroff;
    final id = isPowerOff ? 'poweroff' : 'reboot';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: DdText(isPowerOff ? 'Apagar el equipo' : 'Reiniciar el equipo'),
        content: DdText(
          isPowerOff
              ? 'La Raspberry se apagará. Vas a tener que encenderla a mano.'
              : 'La Raspberry se reiniciará y el kiosco volverá a arrancar.',
        ),
        actions: [
          SizedBox(
            width: 140,
            child: DdButton(
              key: ValueKey<String>('field-control-$id-cancel'),
              label: 'Cancelar',
              dense: true,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
          ),
          SizedBox(
            width: 140,
            child: DdButton(
              key: ValueKey<String>('field-control-$id-confirm'),
              label: isPowerOff ? 'Apagar' : 'Reiniciar',
              dense: true,
              danger: isPowerOff,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await cubit.power(action);
    }
  }
}
