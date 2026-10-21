import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:equatable/equatable.dart';

/// State of the [SystemInfoCubit].
sealed class SystemInfoState extends Equatable {
  const SystemInfoState();
}

final class SystemInfoInitial extends SystemInfoState {
  const SystemInfoInitial();

  @override
  List<Object?> get props => const [];
}

final class SystemInfoLoading extends SystemInfoState {
  const SystemInfoLoading();

  @override
  List<Object?> get props => const [];
}

final class SystemInfoLoaded extends SystemInfoState {
  const SystemInfoLoaded(this.info);

  final SystemInfo info;

  @override
  List<Object?> get props => [info];
}

final class SystemInfoFailed extends SystemInfoState {
  const SystemInfoFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
