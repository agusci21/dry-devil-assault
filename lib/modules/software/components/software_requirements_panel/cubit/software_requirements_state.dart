import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';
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
    this.installingAuditTool,
    this.installError,
    this.auditInstallError,
    this.message,
  });

  final SoftwareReport report;
  final bool installing;

  /// Herramienta de auditoría que se está descargando, o `null`.
  final AuditToolId? installingAuditTool;

  final AppError? installError;
  final AppError? auditInstallError;
  final String? message;

  bool get installingAudit => installingAuditTool != null;

  SoftwareRequirementsLoaded copyWith({
    SoftwareReport? report,
    bool? installing,
    Object? installingAuditTool = _unset,
    Object? installError = _unset,
    Object? auditInstallError = _unset,
    Object? message = _unset,
  }) {
    return SoftwareRequirementsLoaded(
      report ?? this.report,
      installing: installing ?? this.installing,
      installingAuditTool: identical(installingAuditTool, _unset)
          ? this.installingAuditTool
          : installingAuditTool as AuditToolId?,
      installError: identical(installError, _unset)
          ? this.installError
          : installError as AppError?,
      auditInstallError: identical(auditInstallError, _unset)
          ? this.auditInstallError
          : auditInstallError as AppError?,
      message: identical(message, _unset) ? this.message : message as String?,
    );
  }

  @override
  List<Object?> get props => [
    report,
    installing,
    installingAuditTool,
    installError,
    auditInstallError,
    message,
  ];
}

const Object _unset = Object();
