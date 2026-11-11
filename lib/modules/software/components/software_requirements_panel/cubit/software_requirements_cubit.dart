import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_state.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';
import 'package:dry_devil/modules/software/services/software/i_software_service.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';

/// Detects native tools and installs the missing Debian packages.
final class SoftwareRequirementsCubit extends Cubit<SoftwareRequirementsState> {
  SoftwareRequirementsCubit({required ISoftwareService service})
    : _service = service,
      super(const SoftwareRequirementsInitial());

  final ISoftwareService _service;

  Future<void> load() async {
    if (state is SoftwareRequirementsLoading) return;
    emit(const SoftwareRequirementsLoading());
    final output = await _service.check(const CheckSoftwareInput());
    if (isClosed) return;
    switch (output) {
      case CheckSoftwareSuccess(:final report):
        emit(SoftwareRequirementsLoaded(report));
      case CheckSoftwareFailed(:final error):
        emit(SoftwareRequirementsFailed(error));
    }
  }

  Future<void> install() async {
    final current = state;
    if (current is! SoftwareRequirementsLoaded ||
        current.installing ||
        current.installingAudit ||
        current.report.missingPackages.isEmpty) {
      return;
    }
    emit(
      current.copyWith(
        installing: true,
        installingAuditTool: null,
        installError: null,
        auditInstallError: null,
        message: null,
      ),
    );
    final output = await _service.install(
      InstallSoftwareInput(current.report.missingPackages),
    );
    if (isClosed) return;
    switch (output) {
      case InstallSoftwareSuccess(:final report):
        emit(
          SoftwareRequirementsLoaded(
            report,
            message: report.allInstalled
                ? 'Software instalado correctamente.'
                : 'Instalación terminada, pero aún faltan herramientas.',
          ),
        );
      case InstallSoftwareFailed(:final error):
        emit(current.copyWith(installing: false, installError: error));
    }
  }

  /// Descarga una herramienta de auditoría concreta.
  Future<void> installAuditTool(AuditToolId tool) async {
    final current = state;
    if (current is! SoftwareRequirementsLoaded ||
        current.installing ||
        current.installingAudit) {
      return;
    }
    final missing = current.report.missingAuditTools.any(
      (status) => status.id == tool,
    );
    if (!missing) return;

    emit(
      current.copyWith(
        installingAuditTool: tool,
        installing: false,
        auditInstallError: null,
        message: null,
      ),
    );
    final output = await _service.installAuditTools(
      InstallAuditToolsInput([tool]),
    );
    if (isClosed) return;
    switch (output) {
      case InstallAuditToolsSuccess(:final report):
        final stillMissing = report.auditTools.any(
          (status) => status.id == tool && status.isMissing,
        );
        emit(
          SoftwareRequirementsLoaded(
            report,
            message: stillMissing
                ? '${tool.label} se descargó, pero no se pudo detectar.'
                : '${tool.label} instalada correctamente.',
          ),
        );
      case InstallAuditToolsFailed(:final error):
        emit(
          current.copyWith(installingAuditTool: null, auditInstallError: error),
        );
    }
  }
}
