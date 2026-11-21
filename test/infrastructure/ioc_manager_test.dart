import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/i_log_feed.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/app_lifecycle/app_lifecycle.dart';
import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';
import 'package:dry_devil/integrations/app_shutdown/app_shutdown_coordinator.dart';
import 'package:dry_devil/integrations/app_shutdown/i_app_shutdown_coordinator.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_api_client_factory.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_caplet_store.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_event_exporter.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_network_interfaces_source.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_port_allocator.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_port_probe.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client_factory.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_caplet_store.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_event_exporter.dart';
import 'package:dry_devil/integrations/bettercap/i_network_interfaces_source.dart';
import 'package:dry_devil/integrations/bettercap/i_port_allocator.dart';
import 'package:dry_devil/integrations/bettercap/i_port_probe.dart';
import 'package:dry_devil/integrations/filesystem/directory_browser.dart';
import 'package:dry_devil/integrations/filesystem/i_directory_browser.dart';
import 'package:dry_devil/integrations/hashcat/hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/hashcat_resources.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_resources.dart';
import 'package:dry_devil/integrations/hcx_output/hcx_capture_files.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/hotspot/hotspot_runtime_file.dart';
import 'package:dry_devil/integrations/hotspot/i_hotspot_runtime_file.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/integrations/logging/in_memory_log_sink.dart';
import 'package:dry_devil/integrations/nmap_output/i_nmap_xml_output.dart';
import 'package:dry_devil/integrations/nmap_output/nmap_xml_output.dart';
import 'package:dry_devil/integrations/network/i_local_address_source.dart';
import 'package:dry_devil/integrations/network/local_address_source.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/systemd/i_remote_access_daemon.dart';
import 'package:dry_devil/integrations/systemd/remote_access_daemon.dart';
import 'package:dry_devil/integrations/security/hotspot_credentials_generator.dart';
import 'package:dry_devil/integrations/security/i_hotspot_credentials_generator.dart';
import 'package:dry_devil/integrations/storage/hive_bettercap_store.dart';
import 'package:dry_devil/integrations/storage/hive_handshake_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_hashcat_job_store.dart';
import 'package:dry_devil/integrations/storage/hive_hotspot_store.dart';
import 'package:dry_devil/integrations/storage/hive_nmap_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_settings_store.dart';
import 'package:dry_devil/integrations/storage/i_bettercap_store.dart';
import 'package:dry_devil/integrations/storage/i_handshake_history_store.dart';
import 'package:dry_devil/integrations/storage/i_hashcat_job_store.dart';
import 'package:dry_devil/integrations/storage/i_hotspot_store.dart';
import 'package:dry_devil/integrations/storage/i_nmap_history_store.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/integrations/logging/logging_process_runner.dart';
import 'package:dry_devil/integrations/system_info_source/i_system_info_source.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_source.dart';
import 'package:dry_devil/integrations/tls/i_tls_certificate_provider.dart';
import 'package:dry_devil/integrations/tls/tls_certificate_provider.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_run_recorder.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/bettercap_run_recorder.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/i_bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/bettercap_settings_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/i_bettercap_settings_repository.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/bettercap_engine_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/i_bettercap_engine_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/bettercap_history_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/i_bettercap_history_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/bettercap_plan_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/i_bettercap_plan_service.dart';
import 'package:dry_devil/modules/control_api/services/control_http/control_http_server.dart';
import 'package:dry_devil/modules/control_api/services/control_http/i_control_http_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/i_control_server.dart';
import 'package:dry_devil/modules/control_api/services/operations/field_data_port_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/control_api/services/operations/nmap_scan_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_ui_bus.dart';
import 'package:dry_devil/modules/control_api/services/operations/system_ping_operation.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/debug_events_repository.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/i_debug_events_repository.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/query/read_debug_events_query.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/debug_http_service.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/i_debug_http_service.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_cubit.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/field_control_repository.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/i_field_control_repository.dart';
import 'package:dry_devil/modules/field_control/services/field_control/field_control_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/i_field_control_service.dart';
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
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/i_hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/hashcat_service.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/i_hashcat_service.dart';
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
import 'package:dry_devil/modules/nmap/services/nmap_run/i_nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_cubit.dart';
import 'package:dry_devil/modules/power/repositories/power/i_power_repository.dart';
import 'package:dry_devil/modules/power/repositories/power/power_repository.dart';
import 'package:dry_devil/modules/power/services/power/i_power_service.dart';
import 'package:dry_devil/modules/power/services/power/power_service.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/cubit/remote_access_cubit.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_cubit.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/bt_shell_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/i_bt_shell_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/i_remote_access_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/remote_access_repository.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/i_bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/i_remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/i_remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/remote_access_runtime.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_cubit.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/repositories/i_settings_repository.dart';
import 'package:dry_devil/modules/settings/repositories/settings_repository.dart';
import 'package:dry_devil/modules/settings/services/settings/i_settings_service.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';
import 'package:dry_devil/modules/settings/services/settings/settings_service.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';
import 'package:dry_devil/modules/software/repositories/software/software_repository.dart';
import 'package:dry_devil/modules/software/services/software/i_software_service.dart';
import 'package:dry_devil/modules/software/services/software/software_service.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/hotspot_repository.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/i_hotspot_repository.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/hotspot_service.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/i_hotspot_service.dart';

import '../modules/settings/settings_test_helpers.dart';

void main() {
  test('get throws when no dependencies are registered', () {
    IoCManager.reset();
    expect(() => IoCManager.get<AppShellCubit>(), throwsStateError);
  });

  test('registerDependencies resolves every dependency', () async {
    await IoCManager.registerDependencies();

    expect(IoCManager.get<IAppLifecycle>(), isA<AppLifecycle>());
    expect(
      IoCManager.get<IAppShutdownCoordinator>(),
      isA<AppShutdownCoordinator>(),
    );
    expect(IoCManager.get<IAppLogger>(), isA<NoopAppLogger>());
    expect(IoCManager.get<IProcessRunner>(), isA<LoggingProcessRunner>());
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
    expect(IoCManager.get<IPowerRepository>(), isA<PowerRepository>());
    expect(IoCManager.get<IPowerService>(), isA<PowerService>());
    expect(IoCManager.get<PowerCubit>(), isA<PowerCubit>());
    expect(
      IoCManager.get<IFieldControlRepository>(),
      isA<FieldControlRepository>(),
    );
    expect(IoCManager.get<IFieldControlService>(), isA<FieldControlService>());
    final fieldControlCubit = IoCManager.get<FieldControlCubit>();
    expect(fieldControlCubit, isA<FieldControlCubit>());
    addTearDown(fieldControlCubit.close);
    expect(IoCManager.get<IBtShellRepository>(), isA<BtShellRepository>());
    expect(IoCManager.get<IBtShellService>(), isA<BtShellService>());
    expect(IoCManager.get<IHotspotStore>(), isA<HiveHotspotStore>());
    expect(
      IoCManager.get<IHotspotCredentialsGenerator>(),
      isA<HotspotCredentialsGenerator>(),
    );
    expect(IoCManager.get<IHotspotRuntimeFile>(), isA<HotspotRuntimeFile>());
    expect(IoCManager.get<IHotspotRepository>(), isA<HotspotRepository>());
    expect(IoCManager.get<IHotspotService>(), isA<HotspotService>());
    final remoteControlCubit = IoCManager.get<RemoteControlCubit>();
    expect(remoteControlCubit, isA<RemoteControlCubit>());
    addTearDown(remoteControlCubit.close);
    expect(
      IoCManager.get<IRemoteAccessRepository>(),
      isA<RemoteAccessRepository>(),
    );
    expect(IoCManager.get<IRemoteAccessService>(), isA<RemoteAccessService>());
    expect(IoCManager.get<IRemoteAccessRuntime>(), isA<RemoteAccessRuntime>());
    expect(IoCManager.get<IRemoteAccessDaemon>(), isA<RemoteAccessDaemon>());
    expect(IoCManager.get<ILocalAddressSource>(), isA<LocalAddressSource>());
    final remoteAccessCubit = IoCManager.get<RemoteAccessCubit>();
    expect(remoteAccessCubit, isA<RemoteAccessCubit>());
    addTearDown(remoteAccessCubit.close);
    expect(IoCManager.get<INmapCommandBuilder>(), isA<NmapCommandBuilder>());
    expect(IoCManager.get<INmapReportParser>(), isA<NmapReportParser>());
    expect(IoCManager.get<INmapRepository>(), isA<NmapRepository>());
    expect(
      IoCManager.get<INmapHistoryRepository>(),
      isA<NmapHistoryRepository>(),
    );
    expect(IoCManager.get<INmapService>(), isA<NmapService>());
    expect(IoCManager.get<INmapHistoryService>(), isA<NmapHistoryService>());
    expect(IoCManager.get<INmapRunService>(), isA<NmapRunService>());
    expect(IoCManager.get<IOperationUiBus>(), isA<OperationUiBus>());
    expect(IoCManager.get<IOperationRegistry>(), isA<OperationRegistry>());
    expect(IoCManager.get<IControlServer>(), isA<ControlServer>());
    expect(
      IoCManager.get<ITlsCertificateProvider>(),
      isA<TlsCertificateProvider>(),
    );
    expect(IoCManager.get<IControlHttpServer>(), isA<ControlHttpServer>());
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
    expect(IoCManager.get<IHashcatFiles>(), isA<HashcatFiles>());
    expect(IoCManager.get<IHashcatResources>(), isA<HashcatResources>());
    expect(IoCManager.get<IHashcatJobStore>(), isA<HiveHashcatJobStore>());
    expect(IoCManager.get<IHashcatRepository>(), isA<HashcatRepository>());
    expect(IoCManager.get<IHashcatService>(), isA<HashcatService>());
    expect(IoCManager.get<HashcatCubit>(), isA<HashcatCubit>());
    expect(IoCManager.get<IBettercapStore>(), isA<HiveBettercapStore>());
    expect(
      IoCManager.get<IBettercapApiClientFactory>(),
      isA<BettercapApiClientFactory>(),
    );
    expect(IoCManager.get<ICapletStore>(), isA<BettercapCapletStore>());
    expect(IoCManager.get<IPortAllocator>(), isA<BettercapPortAllocator>());
    expect(IoCManager.get<IPortProbe>(), isA<BettercapPortProbe>());
    expect(
      IoCManager.get<INetworkInterfacesSource>(),
      isA<BettercapNetworkInterfacesSource>(),
    );
    expect(
      IoCManager.get<IBettercapEventExporter>(),
      isA<BettercapEventExporter>(),
    );
    expect(
      IoCManager.get<IBettercapHistoryRepository>(),
      isA<BettercapHistoryRepository>(),
    );
    expect(
      IoCManager.get<IBettercapRunRecorder>(),
      isA<BettercapRunRecorder>(),
    );
    expect(
      IoCManager.get<IBettercapSettingsRepository>(),
      isA<BettercapSettingsRepository>(),
    );
    expect(
      IoCManager.get<IBettercapEngineRepository>(),
      isA<BettercapEngineRepository>(),
    );
    expect(
      IoCManager.get<IBettercapEngineService>(),
      isA<BettercapEngineService>(),
    );
    expect(
      IoCManager.get<IBettercapPlanService>(),
      isA<BettercapPlanService>(),
    );
    expect(
      IoCManager.get<IBettercapHistoryService>(),
      isA<BettercapHistoryService>(),
    );
    final bettercapCubit = IoCManager.get<BettercapCubit>();
    expect(bettercapCubit, isA<BettercapCubit>());
    addTearDown(bettercapCubit.close);
    expect(IoCManager.get<ISoftwareRepository>(), isA<SoftwareRepository>());
    expect(IoCManager.get<ISoftwareService>(), isA<SoftwareService>());
    expect(
      IoCManager.get<SoftwareRequirementsCubit>(),
      isA<SoftwareRequirementsCubit>(),
    );
    expect(IoCManager.get<AppShellCubit>(), isA<AppShellCubit>());
    expect(IoCManager.get<ISettingsStore>(), isA<HiveSettingsStore>());
    expect(IoCManager.get<IDirectoryBrowser>(), isA<DirectoryBrowser>());
    expect(IoCManager.get<ISettingsRepository>(), isA<SettingsRepository>());
    expect(IoCManager.get<ISettingsService>(), isA<SettingsService>());
    expect(IoCManager.get<SettingsCubit>(), isA<SettingsCubit>());
  });

  test('hashcat stack is lazy and its cubits come from a factory', () {
    IoCManager.reset();
    IoCManager.registerDependencies(injector: Injector());

    final files = IoCManager.get<IHashcatFiles>();
    expect(files, same(IoCManager.get<IHashcatFiles>()));
    final resources = IoCManager.get<IHashcatResources>();
    expect(resources, same(IoCManager.get<IHashcatResources>()));
    final jobStore = IoCManager.get<IHashcatJobStore>();
    expect(jobStore, same(IoCManager.get<IHashcatJobStore>()));
    final repository = IoCManager.get<IHashcatRepository>();
    expect(repository, same(IoCManager.get<IHashcatRepository>()));
    final service = IoCManager.get<IHashcatService>();
    expect(service, same(IoCManager.get<IHashcatService>()));

    final first = IoCManager.get<HashcatCubit>();
    final second = IoCManager.get<HashcatCubit>();
    expect(first, isNot(same(second)));
    addTearDown(first.close);
    addTearDown(second.close);

    final seeded = IoCManager.get<HashcatCubitFactory>()(null);
    expect(seeded, isA<HashcatCubit>());
    addTearDown(seeded.close);
  });

  test('uses the injected settings store for the settings stack', () async {
    IoCManager.reset();
    final store = FakeSettingsStore(<String, Object?>{
      'logLevel': 'debug',
      'debugHttpEnabled': true,
      'debugHttpPort': 8080,
    });
    IoCManager.registerDependencies(settingsStore: store);

    expect(IoCManager.get<ISettingsStore>(), same(store));
    expect(IoCManager.get<IDirectoryBrowser>(), isA<DirectoryBrowser>());
    expect(IoCManager.get<ISettingsRepository>(), isA<SettingsRepository>());
    final service = IoCManager.get<ISettingsService>();
    expect(service, isA<SettingsService>());
    final cubit = IoCManager.get<SettingsCubit>();
    expect(cubit, isA<SettingsCubit>());
    addTearDown(cubit.close);

    final loaded = await service.load(const LoadSettingsInput());
    expect(
      loaded,
      const LoadSettingsSuccess(
        AppSettings(
          logLevel: AppLogLevel.debug,
          debugHttpEnabled: true,
          debugHttpPort: 8080,
        ),
      ),
    );
  });

  test('uses the injected log feed for the debug repository', () async {
    IoCManager.reset();
    final feed = InMemoryLogSink();
    IoCManager.registerDependencies(logFeed: feed);

    expect(IoCManager.get<ILogFeed>(), same(feed));
    final repository = IoCManager.get<IDebugEventsRepository>();
    expect(repository, isA<DebugEventsRepository>());
    expect(IoCManager.get<IDebugHttpService>(), isA<DebugHttpService>());

    await feed.write(
      AppLogEntry(
        timestamp: DateTime.utc(2026, 1, 1),
        level: AppLogLevel.info,
        event: 'debug.injected',
        message: 'Entrada del feed inyectado',
      ),
    );

    final result = repository.read(const ReadDebugEventsQuery());
    expect(result.valueOrNull, hasLength(1));
    expect(result.valueOrNull!.single.event, 'debug.injected');
  });

  test('fallback log feed is an empty InMemoryLogSink', () {
    IoCManager.reset();
    IoCManager.registerDependencies();

    final feed = IoCManager.get<ILogFeed>();
    expect(feed, isA<InMemoryLogSink>());
    expect(feed.backlog, isEmpty);

    final repository = IoCManager.get<IDebugEventsRepository>();
    expect(repository, isA<DebugEventsRepository>());
    expect(repository.read(const ReadDebugEventsQuery()).valueOrNull, isEmpty);
    expect(IoCManager.get<IDebugHttpService>(), isA<DebugHttpService>());
  });

  test('control API stack resolves and exposes the v1 catalog', () async {
    await IoCManager.registerDependencies();

    expect(IoCManager.get<INmapRunService>(), isA<NmapRunService>());
    expect(IoCManager.get<IOperationUiBus>(), isA<OperationUiBus>());
    final registry = IoCManager.get<IOperationRegistry>();
    expect(registry, isA<OperationRegistry>());
    expect(registry.find('nmap', 'scan'), isA<NmapScanOperation>());
    expect(registry.find('system', 'ping'), isA<SystemPingOperation>());
    expect(registry.find('field', 'data_port'), isA<FieldDataPortOperation>());
    expect(registry.find('dos', 'capabilities'), isNotNull);
    expect(registry.find('dos', 'start'), isNotNull);
    expect(registry.find('dos', 'stop'), isNotNull);
    expect(registry.find('dos', 'history'), isNotNull);
    expect(registry.find('nmap', 'unknown'), isNull);

    final catalog = registry.catalog();
    expect(
      [for (final module in catalog) module.id],
      ['dos', 'field', 'nmap', 'sharing', 'system', 'trusted_devices', 'wifi'],
    );
    final dosModule = catalog.firstWhere((module) => module.id == 'dos');
    final fieldModule = catalog.firstWhere((module) => module.id == 'field');
    final nmapModule = catalog.firstWhere((module) => module.id == 'nmap');
    final systemModule = catalog.firstWhere((module) => module.id == 'system');
    expect(
      [for (final action in dosModule.actions) action.id],
      ['capabilities', 'history', 'start', 'stop'],
    );
    expect(
      [for (final action in fieldModule.actions) action.id],
      ['data_port'],
    );
    expect([for (final action in nmapModule.actions) action.id], ['scan']);
    expect([for (final action in systemModule.actions) action.id], ['ping']);

    final server = IoCManager.get<IControlServer>();
    expect(server, isA<ControlServer>());
    expect(server, same(IoCManager.get<IControlServer>()));
    expect(server.isRunning, isFalse);
    expect(server.port, isNull);
  });
}
