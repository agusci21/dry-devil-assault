import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_cubit.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_state.dart';

/// Remote-control section of Settings.
///
/// Exposes the Bluetooth shell switch without a keyboard. Every action is
/// delegated to [RemoteControlCubit]; the widget never talks to a service
/// directly. The Settings panel already provides the scroll area, so the
/// section is a plain [Column].
final class RemoteControlSection extends StatefulWidget {
  const RemoteControlSection({super.key, this.cubit});

  final RemoteControlCubit? cubit;

  @override
  State<RemoteControlSection> createState() => _RemoteControlSectionState();
}

class _RemoteControlSectionState extends State<RemoteControlSection> {
  late final bool _ownsCubit = widget.cubit == null;
  late final RemoteControlCubit _cubit =
      widget.cubit ?? IoCManager.get<RemoteControlCubit>();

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
    return BlocBuilder<RemoteControlCubit, RemoteControlState>(
      bloc: _cubit,
      builder: (context, state) =>
          _RemoteControlView(state: state, cubit: _cubit),
    );
  }
}

class _RemoteControlView extends StatelessWidget {
  const _RemoteControlView({required this.state, required this.cubit});

  final RemoteControlState state;
  final RemoteControlCubit cubit;

  @override
  Widget build(BuildContext context) {
    final waitingFirstStatus = state.isLoading && state.status == null;
    final (statusColor, statusLabel) = _status();

    return DdPanel(
      title: 'Terminal por Bluetooth',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (waitingFirstStatus)
            const DdProgress(label: 'Leyendo estado…')
          else
            DdStatusIndicator(color: statusColor, label: statusLabel),
          const SizedBox(height: DdSpacing.sm),
          DdSwitch(
            key: const ValueKey<String>('remote-control-toggle'),
            label: 'Shell por Bluetooth',
            subtitle:
                'Permite abrir una terminal desde el teléfono. '
                'Apagarlo corta el acceso remoto.',
            value: state.isOn,
            onChanged: (!state.isAvailable || state.isBusy)
                ? null
                : cubit.toggle,
          ),
          if (!state.isAvailable && state.status != null) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdAlert(
              message:
                  'El servicio dry-devil-btshell.service no está '
                  'instalado en esta Raspberry.',
            ),
          ],
          if (state.error != null) ...[
            const SizedBox(height: DdSpacing.sm),
            DdAlert(message: state.error!.message, onRetry: cubit.load),
          ],
        ],
      ),
    );
  }

  (Color, String) _status() {
    if (state.isBusy) return (AppColors.warning, 'Cambiando…');
    if (state.isOn) return (AppColors.success, 'Activa');
    return (AppColors.textSecondary, 'Inactiva');
  }
}
