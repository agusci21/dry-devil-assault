import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/app_lifecycle/app_lifecycle.dart';
import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';
import 'package:dry_devil/integrations/hcx_output/hcx_capture_files.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/nmap_output/i_nmap_xml_output.dart';
import 'package:dry_devil/integrations/nmap_output/nmap_xml_output.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/storage/hive_handshake_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_nmap_history_store.dart';
import 'package:dry_devil/integrations/storage/i_handshake_history_store.dart';
import 'package:dry_devil/integrations/storage/i_nmap_history_store.dart';
import 'package:dry_devil/integrations/process/process_runner.dart';
import 'package:dry_devil/integrations/system_info_source/i_system_info_source.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_source.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/i_handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/services/handshake/handshake_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake/i_handshake_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';
import 'package:dry_devil/modules/home/repositories/system_info/i_system_info_repository.dart';
import 'package:dry_devil/modules/home/repositories/system_info/system_info_repository.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/system_info_service.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_cubit.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/i_nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/i_nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/nmap/i_nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap/nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/i_nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';
import 'package:dry_devil/modules/software/repositories/software/software_repository.dart';
import 'package:dry_devil/modules/software/services/software/i_software_service.dart';
import 'package:dry_devil/modules/software/services/software/software_service.dart';

void main() {
  test('get throws when no dependencies are registered', () {
    IoCManager.reset();
    expect(() => IoCManager.get<AppShellCubit>(), throwsStateError);
  });

  test('registerDependencies resolves every dependency', () {
    IoCManager.registerDependencies();

    expect(IoCManager.get<IAppLifecycle>(), isA<AppLifecycle>());
    expect(IoCManager.get<IProcessRunner>(), isA<ProcessRunner>());
    expect(
      IoCManager.get<INmapXmlOutputFactory>(),
      isA<NmapXmlOutputFactory>(),
    );
    expect(IoCManager.get<INmapHistoryStore>(), isA<HiveNmapHistoryStore>());
    expect(IoCManager.get<IHcxCaptureFiles>(), isA<HcxCaptureFiles>());
    expect(
      IoCManager.get<IHandshakeHistoryStore>(),
      isA<HiveHandshakeHistoryStore>(),
    );
    expect(IoCManager.get<IHandshakeParser>(), isA<HandshakeParser>());
    expect(IoCManager.get<ISystemInfoSource>(), isA<SystemInfoSource>());
    expect(
      IoCManager.get<ISystemInfoRepository>(),
      isA<SystemInfoRepository>(),
    );
    expect(IoCManager.get<ISystemInfoService>(), isA<SystemInfoService>());
    expect(IoCManager.get<SystemInfoCubit>(), isA<SystemInfoCubit>());
    expect(IoCManager.get<INmapCommandBuilder>(), isA<NmapCommandBuilder>());
    expect(IoCManager.get<INmapReportParser>(), isA<NmapReportParser>());
    expect(IoCManager.get<INmapRepository>(), isA<NmapRepository>());
    expect(
      IoCManager.get<INmapHistoryRepository>(),
      isA<NmapHistoryRepository>(),
    );
    expect(IoCManager.get<INmapService>(), isA<NmapService>());
    expect(IoCManager.get<INmapHistoryService>(), isA<NmapHistoryService>());
    expect(IoCManager.get<NmapCubit>(), isA<NmapCubit>());
    expect(IoCManager.get<NmapHistoryCubit>(), isA<NmapHistoryCubit>());
    expect(IoCManager.get<IHandshakeRepository>(), isA<HandshakeRepository>());
    expect(
      IoCManager.get<IHandshakeHistoryRepository>(),
      isA<HandshakeHistoryRepository>(),
    );
    expect(IoCManager.get<IHandshakeService>(), isA<HandshakeService>());
    expect(
      IoCManager.get<IHandshakeHistoryService>(),
      isA<HandshakeHistoryService>(),
    );
    expect(IoCManager.get<HandshakeCubit>(), isA<HandshakeCubit>());
    expect(
      IoCManager.get<HandshakeHistoryCubit>(),
      isA<HandshakeHistoryCubit>(),
    );
    expect(IoCManager.get<ISoftwareRepository>(), isA<SoftwareRepository>());
    expect(IoCManager.get<ISoftwareService>(), isA<SoftwareService>());
    expect(
      IoCManager.get<SoftwareRequirementsCubit>(),
      isA<SoftwareRequirementsCubit>(),
    );
    expect(IoCManager.get<AppShellCubit>(), isA<AppShellCubit>());
  });
}
