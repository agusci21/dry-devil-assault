import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_state.dart';
import 'package:dry_devil/modules/shell/entities/feature_option.dart';

/// Coordinates the app shell: which feature is selected, whether the left
/// panel is expanded, and the app exit request.
final class AppShellCubit extends Cubit<AppShellState> {
  AppShellCubit({required IAppLifecycle appLifecycle})
    : _appLifecycle = appLifecycle,
      super(
        const AppShellState(selected: FeatureOption.home, panelExpanded: true),
      );

  final IAppLifecycle _appLifecycle;

  void select(FeatureOption option) => emit(state.copyWith(selected: option));

  void togglePanel() =>
      emit(state.copyWith(panelExpanded: !state.panelExpanded));

  /// Requests the app to terminate (kiosk exit button).
  void closeApp() => _appLifecycle.close();
}
