import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';

/// Contract for detecting and installing the native auditing tools.
abstract interface class ISoftwareService {
  Future<CheckSoftwareOutput> check(CheckSoftwareInput input);

  Future<InstallSoftwareOutput> install(InstallSoftwareInput input);

  /// Instala las herramientas descargables del Home.
  Future<InstallAuditToolsOutput> installAuditTools(
    InstallAuditToolsInput input,
  );
}
