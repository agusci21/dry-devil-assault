import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/steps/handshake_adapter_step.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/steps/handshake_confirm_step.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/steps/handshake_options_step.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/steps/handshake_target_step.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_execution_view.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';

/// Handshake capture feature component.
///
/// A four-step wizard (adapter, target, options, confirm) followed by the live
/// console and the converted-hash summary.
final class HandshakePanel extends StatefulWidget {
  const HandshakePanel({super.key, this.cubit, this.ownsCubit = true});

  final HandshakeCubit? cubit;
  final bool ownsCubit;

  @override
  State<HandshakePanel> createState() => _HandshakePanelState();
}

class _HandshakePanelState extends State<HandshakePanel> {
  late final HandshakeCubit _cubit =
      widget.cubit ?? IoCManager.get<HandshakeCubit>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.initialize();
    });
  }

  @override
  void dispose() {
    if (widget.ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HandshakeCubit, HandshakeState>(
      bloc: _cubit,
      buildWhen: (previous, current) =>
          previous.step != current.step ||
          previous.config != current.config ||
          previous.phase != current.phase ||
          previous.command != current.command ||
          previous.environmentKnown != current.environmentKnown ||
          previous.toolInfo != current.toolInfo ||
          previous.backend != current.backend ||
          previous.isRoot != current.isRoot ||
          previous.environmentError != current.environmentError ||
          previous.managementMessage != current.managementMessage ||
          previous.interfaces != current.interfaces ||
          previous.interfacesLoading != current.interfacesLoading ||
          previous.interfacesError != current.interfacesError ||
          previous.accessPoints != current.accessPoints ||
          previous.newAccessPointBssids != current.newAccessPointBssids ||
          previous.scanning != current.scanning ||
          previous.scanError != current.scanError ||
          previous.networkActivity != current.networkActivity,
      builder: (context, state) {
        if (state.phase != HandshakePhase.configuring) {
          return HandshakeExecutionView(cubit: _cubit);
        }
        return DdScrollArea(
          key: ValueKey(state.step),
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.managementMessage != null) ...[
                DdAlert(message: state.managementMessage!),
                const SizedBox(height: DdSpacing.sm),
              ],
              if (state.environmentError != null &&
                  state.step != HandshakeStep.adapter) ...[
                DdAlert(
                  message: state.environmentError!,
                  onRetry: _cubit.retryEnvironment,
                ),
                const SizedBox(height: DdSpacing.sm),
              ],
              if (state.privilegeWarning != null &&
                  state.step != HandshakeStep.adapter &&
                  state.step != HandshakeStep.confirm) ...[
                DdAlert(message: state.privilegeWarning!),
                const SizedBox(height: DdSpacing.sm),
              ],
              _stepContent(state),
            ],
          ),
        );
      },
    );
  }

  Widget _stepContent(HandshakeState state) {
    return switch (state.step) {
      HandshakeStep.adapter => HandshakeAdapterStep(
        state: state,
        cubit: _cubit,
      ),
      HandshakeStep.target => HandshakeTargetStep(state: state, cubit: _cubit),
      HandshakeStep.options => HandshakeOptionsStep(
        state: state,
        cubit: _cubit,
      ),
      HandshakeStep.confirm => HandshakeConfirmStep(
        state: state,
        cubit: _cubit,
      ),
    };
  }
}
