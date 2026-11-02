import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';

/// State of the software requirements panel.
sealed class SoftwareRequirementsState extends Equatable {
  const SoftwareRequirementsState();

  @override
  List<Object?> get props => const [];
}

final class SoftwareRequirementsInitial extends SoftwareRequirementsState {
  const SoftwareRequirementsInitial();
}

final class SoftwareRequirementsLoading extends SoftwareRequirementsState {
  const SoftwareRequirementsLoading();
}

final class SoftwareRequirementsFailed extends SoftwareRequirementsState {
  const SoftwareRequirementsFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}

final class SoftwareRequirementsLoaded extends SoftwareRequirementsState {
  const SoftwareRequirementsLoaded(
    this.report, {
    this.installing = false,
    this.installError,
    this.message,
  });

  final SoftwareReport report;
  final bool installing;
  final AppError? installError;
  final String? message;

  SoftwareRequirementsLoaded copyWith({
    SoftwareReport? report,
    bool? installing,
    Object? installError = _unset,
    Object? message = _unset,
  }) {
    return SoftwareRequirementsLoaded(
      report ?? this.report,
      installing: installing ?? this.installing,
      installError: identical(installError, _unset)
          ? this.installError
          : installError as AppError?,
      message: identical(message, _unset) ? this.message : message as String?,
    );
  }

  @override
  List<Object?> get props => [report, installing, installError, message];
}

const Object _unset = Object();
