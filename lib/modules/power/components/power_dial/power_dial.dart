import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_speed_dial.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_cubit.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_state.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';

/// Header control that groups app exit, shutdown, app restart and reboot.
///
/// A "componente": it owns a [PowerCubit] (injected by constructor or resolved
/// from the locator) and surfaces failures as a modal [DdAlert].
final class PowerDial extends StatefulWidget {
  const PowerDial({
    super.key,
    this.cubit,
    required this.onExit,
    this.size = 40,
  });

  final PowerCubit? cubit;

  /// Closes the app (the "Salir" action).
  final VoidCallback onExit;

  /// Trigger size, matching the surrounding header controls.
  final double size;

  @override
  State<PowerDial> createState() => _PowerDialState();
}

class _PowerDialState extends State<PowerDial> {
  late final PowerCubit _cubit;

  @override
  void initState() {
    super.initState();
    _cubit = widget.cubit ?? IoCManager.get<PowerCubit>();
  }

  Future<void> _showError(String message) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(DdSpacing.md),
        child: DdPanel(
          title: 'No se pudo completar la acción',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdAlert(message: message),
              const SizedBox(height: DdSpacing.sm),
              DdButton(
                key: const ValueKey<String>('power-error-dismiss'),
                label: 'Cerrar',
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    _cubit.dismissError();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<PowerCubit, PowerState>(
      bloc: _cubit,
      listenWhen: (previous, current) => current is PowerFailed,
      listener: (context, state) {
        if (state is PowerFailed) {
          _showError(state.error.message);
        }
      },
      child: DdSpeedDial(
        key: const ValueKey<String>('power-dial'),
        semanticsLabel: 'Acciones de energía',
        icon: Icons.power_settings_new,
        size: widget.size,
        actions: [
          DdSpeedDialAction(
            key: const ValueKey<String>('power-action-exit'),
            icon: Icons.logout,
            label: 'Salir',
            onPressed: widget.onExit,
          ),
          DdSpeedDialAction(
            key: const ValueKey<String>('power-action-shutdown'),
            icon: Icons.power_settings_new,
            label: 'Apagar',
            danger: true,
            onPressed: () => _cubit.requestAction(PowerAction.shutdown),
          ),
          DdSpeedDialAction(
            key: const ValueKey<String>('power-action-restart-app'),
            icon: Icons.refresh,
            label: 'Reiniciar app',
            onPressed: () => _cubit.requestAction(PowerAction.restartApp),
          ),
          DdSpeedDialAction(
            key: const ValueKey<String>('power-action-reboot'),
            icon: Icons.restart_alt,
            label: 'Reiniciar dispositivo',
            onPressed: () => _cubit.requestAction(PowerAction.reboot),
          ),
        ],
      ),
    );
  }
}
