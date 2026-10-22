import 'package:dry_devil/integrations/app_lifecycle/app_lifecycle.dart';
import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';
import 'package:dry_devil/integrations/hcx_output/hcx_capture_files.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/injector/i_injector.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/integrations/nmap_output/i_nmap_xml_output.dart';
import 'package:dry_devil/integrations/nmap_output/nmap_xml_output.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/process/process_runner.dart';
import 'package:dry_devil/integrations/storage/hive_handshake_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_nmap_history_store.dart';
import 'package:dry_devil/integrations/storage/i_handshake_history_store.dart';
import 'package:dry_devil/integrations/storage/i_nmap_history_store.dart';
import 'package:dry_devil/integrations/system_info_source/i_system_info_source.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_source.dart';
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
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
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

/// Composition root. Registers every dependency in the service locator.
abstract final class IoCManager {
  static IInjector? _injector;

  static void registerDependencies({IInjector? injector}) {
    _injector = injector ?? Injector();
    final i = _injector!;

    i
      ..registerLazySingleton<IAppLifecycle>(AppLifecycle.new)
      ..registerLazySingleton<IProcessRunner>(ProcessRunner.new)
      ..registerLazySingleton<INmapXmlOutputFactory>(NmapXmlOutputFactory.new)
      ..registerLazySingleton<INmapHistoryStore>(
        () => const HiveNmapHistoryStore(),
      )
      ..registerLazySingleton<IHcxCaptureFiles>(HcxCaptureFiles.new)
      ..registerLazySingleton<IHandshakeHistoryStore>(
        () => const HiveHandshakeHistoryStore(),
      )
      ..registerLazySingleton<IHandshakeParser>(
        () => const HandshakeParser(),
      )
      ..registerLazySingleton<ISystemInfoSource>(
        () => SystemInfoSource(processRunner: i.resolve<IProcessRunner>()),
      )
      ..registerLazySingleton<ISystemInfoRepository>(
        () => SystemInfoRepository(source: i.resolve<ISystemInfoSource>()),
      )
      ..registerLazySingleton<ISystemInfoService>(
        () => SystemInfoService(repository: i.resolve<ISystemInfoRepository>()),
      )
      ..registerFactory<SystemInfoCubit>(
        () => SystemInfoCubit(service: i.resolve<ISystemInfoService>()),
      )
      ..registerLazySingleton<INmapCommandBuilder>(
        () => const NmapCommandBuilder(),
      )
      ..registerLazySingleton<INmapReportParser>(() => const NmapReportParser())
      ..registerLazySingleton<INmapRepository>(
        () => NmapRepository(
          processRunner: i.resolve<IProcessRunner>(),
          xmlOutputFactory: i.resolve<INmapXmlOutputFactory>(),
        ),
      )
      ..registerLazySingleton<INmapHistoryRepository>(
        () => NmapHistoryRepository(store: i.resolve<INmapHistoryStore>()),
      )
      ..registerLazySingleton<INmapService>(
        () => NmapService(repository: i.resolve<INmapRepository>()),
      )
      ..registerLazySingleton<INmapHistoryService>(
        () =>
            NmapHistoryService(repository: i.resolve<INmapHistoryRepository>()),
      )
      ..registerFactory<NmapCubit>(
        () => NmapCubit(
          service: i.resolve<INmapService>(),
          builder: i.resolve<INmapCommandBuilder>(),
          reportParser: i.resolve<INmapReportParser>(),
          historyService: i.resolve<INmapHistoryService>(),
          systemInfoService: i.resolve<ISystemInfoService>(),
        ),
      )
      ..registerFactory<NmapHistoryCubit>(
        () => NmapHistoryCubit(service: i.resolve<INmapHistoryService>()),
      )
      ..registerLazySingleton<IHandshakeRepository>(
        () => HandshakeRepository(
          processRunner: i.resolve<IProcessRunner>(),
          captureFiles: i.resolve<IHcxCaptureFiles>(),
          parser: i.resolve<IHandshakeParser>(),
        ),
      )
      ..registerLazySingleton<IHandshakeHistoryRepository>(
        () => HandshakeHistoryRepository(
          store: i.resolve<IHandshakeHistoryStore>(),
        ),
      )
      ..registerLazySingleton<IHandshakeService>(
        () => HandshakeService(repository: i.resolve<IHandshakeRepository>()),
      )
      ..registerLazySingleton<IHandshakeHistoryService>(
        () => HandshakeHistoryService(
          repository: i.resolve<IHandshakeHistoryRepository>(),
        ),
      )
      ..registerFactory<HandshakeCubit>(
        () => HandshakeCubit(
          service: i.resolve<IHandshakeService>(),
          historyService: i.resolve<IHandshakeHistoryService>(),
          parser: i.resolve<IHandshakeParser>(),
        ),
      )
      ..registerFactory<HandshakeHistoryCubit>(
        () => HandshakeHistoryCubit(
          service: i.resolve<IHandshakeHistoryService>(),
        ),
      )
      ..registerLazySingleton<ISoftwareRepository>(
        () => SoftwareRepository(
          processRunner: i.resolve<IProcessRunner>(),
        ),
      )
      ..registerLazySingleton<ISoftwareService>(
        () => SoftwareService(repository: i.resolve<ISoftwareRepository>()),
      )
      ..registerFactory<SoftwareRequirementsCubit>(
        () => SoftwareRequirementsCubit(
          service: i.resolve<ISoftwareService>(),
        ),
      )
      ..registerFactory<AppShellCubit>(
        () => AppShellCubit(appLifecycle: i.resolve<IAppLifecycle>()),
      );
  }

  /// Clears the registered injector. Intended for tests and re-initialization.
  static void reset() {
    _injector = null;
  }

  static T get<T extends Object>() {
    final injector = _injector;
    if (injector == null) {
      throw StateError(
        'IoCManager no está registrado. Llama a registerDependencies() primero.',
      );
    }
    return injector.resolve<T>();
  }
}
