import 'package:dry_devil/modules/shell/entities/feature_option.dart';
import 'package:equatable/equatable.dart';

/// State of the [AppShellCubit].
final class AppShellState extends Equatable {
  const AppShellState({required this.selected, required this.panelExpanded});

  final FeatureOption selected;
  final bool panelExpanded;

  AppShellState copyWith({FeatureOption? selected, bool? panelExpanded}) {
    return AppShellState(
      selected: selected ?? this.selected,
      panelExpanded: panelExpanded ?? this.panelExpanded,
    );
  }

  @override
  List<Object?> get props => [selected, panelExpanded];
}
