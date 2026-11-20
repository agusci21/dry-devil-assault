import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/openvas/services/runtime/i_openvas_runtime_service.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_runtime_snapshot.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_requirements.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/openvas/entities/docker_compose_status.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/system_info_panel.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/shell/components/app_shell/app_shell.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/nmap_panel.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/nmap_history_panel.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_cubit.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_cubit.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_state.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';
import 'package:dry_devil/modules/power/services/power/i_power_service.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_input.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_output.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_cubit.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_cubit.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/settings_panel.dart';
import 'package:dry_devil/modules/shell/entities/feature_option.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/vulnerabilities_panel.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_api_status.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/i_remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/stop/stop_remote_access_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/hotspot_panel.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/i_hotspot_service.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_output.dart';

import '../nmap/nmap_fixtures.dart';
import '../nmap/nmap_test_helpers.dart';
import '../settings/settings_test_helpers.dart';
import '../software/software_test_helpers.dart';

import '../../test_helpers.dart';

final class _FakeOpenVasRuntimeService implements IOpenVasRuntimeService {
  static const _snapshot = OpenVasRuntimeSnapshot(
    compose: DockerComposeStatus(
      dockerInstalled: true,
      composeInstalled: true,
      projectPresent: false,
      running: false,
      serviceCount: 0,
      runningCount: 0,
    ),
    requirements: OpenVasRequirements(items: []),
  );

  @override
  Future<OpenVasRuntimeSnapshot> snapshot() async => _snapshot;

  @override
  Future<Result<void>> install({void Function(String line)? onLog}) async =>
      const Success<void>(null);

  @override
  Future<Result<void>> start({void Function(String line)? onLog}) async =>
      const Success<void>(null);

  @override
  Future<Result<void>> stop() async => const Success<void>(null);

  @override
  Future<Result<List<GvmServer>>> discover() async =>
      const Success<List<GvmServer>>([]);

  @override
  Future<Result<void>> selectEndpoint(OpenVasEndpoint? endpoint) async =>
      const Success<void>(null);
}

final class _FakeRemoteAccessRuntime implements IRemoteAccessRuntime {
  static const _status = RemoteApiStatus(
    config: RemoteAccessConfig(enabled: false),
  );

  @override
  Future<RemoteApiStatusOutput> status(RemoteApiStatusInput input) async =>
      const RemoteApiStatusSuccess(_status);

  @override
  Future<RemoteApiStatusOutput> apply(ApplyRemoteAccessInput input) async =>
      const RemoteApiStatusSuccess(_status);

  @override
  Future<RemoteApiStatusOutput> stop(StopRemoteAccessInput input) async =>
      const RemoteApiStatusSuccess(_status);
}

final class _FakePowerService implements IPowerService {
  final List<PowerAction> actions = [];

  @override
  Future<RunPowerActionOutput> runPowerAction(RunPowerActionInput input) async {
    actions.add(input.action);
    return const RunPowerActionSuccess();
  }
}

const HotspotConfig _hotspotConfig = HotspotConfig(
  ssid: 'dry-devil',
  password: 'password123',
  hidden: false,
  enabled: true,
);
const HotspotStatus _hotspotStatus = HotspotStatus(
  running: true,
  config: _hotspotConfig,
);

final class _FakeHotspotService implements IHotspotService {
  @override
  Future<ReadHotspotStatusOutput> readStatus(
    ReadHotspotStatusInput input,
  ) async => const ReadHotspotStatusSuccess(_hotspotStatus);

  @override
  Future<SetHotspotEnabledOutput> setEnabled(
    SetHotspotEnabledInput input,
  ) async => const SetHotspotEnabledSuccess(_hotspotStatus);

  @override
  Future<SetHotspotHiddenOutput> setHidden(SetHotspotHiddenInput input) async =>
      const SetHotspotHiddenSuccess(_hotspotConfig);

  @override
  Future<RegenerateCredentialsOutput> regenerateCredentials(
    RegenerateCredentialsInput input,
  ) async => const RegenerateCredentialsSuccess(_hotspotConfig);
}

void _registerFakeIoc({
  NmapCubit? nmapCubit,
  NmapHistoryCubit? historyCubit,
  FakeSettingsService? settingsService,
  FakeAppLifecycle? lifecycle,
  PowerCubit? powerCubit,
}) {
  final injector = Injector();
  IoCManager.registerDependencies(injector: injector);
  injector.registerFactory<SystemInfoCubit>(
    () => SystemInfoCubit(
      service: FakeSystemInfoService(GetSystemInfoSuccess(buildSystemInfo())),
    ),
  );
  injector.registerFactory<NmapCubit>(
    () =>
        nmapCubit ??
        NmapCubit(
          service: FakeNmapService(),
          builder: const NmapCommandBuilder(),
          reportParser: const NmapReportParser(),
          historyService: FakeNmapHistoryService(),
        ),
  );
  injector.registerFactory<NmapHistoryCubit>(
    () =>
        historyCubit ??
        NmapHistoryCubit(
          service: FakeNmapHistoryService()
            ..historyOutput = const GetNmapHistorySuccess([]),
        ),
  );
  injector.registerFactory<SoftwareRequirementsCubit>(
    () => SoftwareRequirementsCubit(service: FakeSoftwareService()),
  );
  injector.registerFactory<SettingsCubit>(
    () => SettingsCubit(
      service: settingsService ?? FakeSettingsService(),
      lifecycle: lifecycle ?? FakeAppLifecycle(),
    ),
  );
  injector.registerFactory<PowerCubit>(
    () => powerCubit ?? PowerCubit(service: _FakePowerService()),
  );
  injector.registerFactory<RemoteControlCubit>(
    () => RemoteControlCubit(service: FakeBtShellService()),
  );
  injector.registerSingleton<IHotspotService>(_FakeHotspotService());
  injector.registerSingleton<IRemoteAccessRuntime>(_FakeRemoteAccessRuntime());
  injector.registerSingleton<IOpenVasRuntimeService>(
    _FakeOpenVasRuntimeService(),
  );
}

Finder _statusSemantics(String label) {
  return find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.label == 'Estado del host: $label',
  );
}

Widget _shell({AppShellCubit? cubit, PowerCubit? powerCubit}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: AppShell(
      cubit: cubit ?? AppShellCubit(appLifecycle: FakeAppLifecycle()),
      powerCubit: powerCubit,
    ),
  );
}

Future<NmapCubit> _finishedCubit({NmapScanReport? report}) async {
  final handle = FakeProcessHandle();
  final service = FakeNmapService()
    ..startOutput = StartNmapScanSuccess(
      fakeSession(handle, reportXml: Future.value('<nmaprun/>')),
    );
  final parser = FakeNmapReportParser()
    ..output = ParseNmapReportSuccess(report ?? sampleScanReport());
  final cubit = NmapCubit(
    service: service,
    builder: const NmapCommandBuilder(),
    reportParser: parser,
    historyService: FakeNmapHistoryService(),
  );
  await cubit.initialize();
  cubit.updateConfig(const NmapScanConfig(targets: '10.0.0.0/24'));
  cubit.goToStep(NmapStep.confirm);
  await cubit.start();
  await handle.finish(0);
  await Future<void>.value();
  await Future<void>.value();
  return cubit;
}

Future<(NmapCubit, FakeProcessHandle)> _runningCubit() async {
  final handle = FakeProcessHandle();
  final service = FakeNmapService()
    ..startOutput = StartNmapScanSuccess(fakeSession(handle));
  final cubit = NmapCubit(
    service: service,
    builder: const NmapCommandBuilder(),
    reportParser: const NmapReportParser(),
    historyService: FakeNmapHistoryService(),
  );
  await cubit.initialize();
  cubit.updateConfig(const NmapScanConfig(targets: '10.0.0.0/24'));
  cubit.goToStep(NmapStep.confirm);
  await cubit.start();
  return (cubit, handle);
}

void main() {
  testWidgets('shows the expanded panel with all features and the home', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    expect(find.text('Escaneo de redes'), findsOneWidget);
    expect(find.text('Historial'), findsOneWidget);
    expect(find.text('Vulnerabilidades'), findsOneWidget);
    expect(find.text('Captura de handshakes'), findsOneWidget);
    // El panel puede renderizar la lista compacta y la expandida a la vez.
    expect(find.text('Bettercap'), findsWidgets);
    await tester.tap(
      find.byKey(const ValueKey<String>('feature-panel-page-down')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ajustes'), findsOneWidget);
    expect(find.byType(SystemInfoPanel), findsOneWidget);
  });

  testWidgets('collapses and expands the panel', (tester) async {
    setViewport(tester, const Size(1024, 768));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.byType(SystemInfoPanel), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
  });

  testWidgets('collapsed panel places the toggle in the top-left corner', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();

    final center = tester.getCenter(find.byIcon(Icons.menu));
    expect(center.dx, lessThanOrEqualTo(50));
    expect(center.dy, lessThanOrEqualTo(50));
  });

  testWidgets('selecting history shows the saved scans panel', (tester) async {
    setViewport(tester, const Size(1024, 768));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();

    expect(find.byType(NmapHistoryPanel), findsOneWidget);
    expect(find.byType(SystemInfoPanel), findsNothing);
  });

  testWidgets('selecting a feature shows the coming-soon placeholder', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(DdButton, 'Vulnerabilidades'));
    await tester.pumpAndSettle();

    expect(find.byType(VulnerabilitiesPanel), findsOneWidget);
    expect(find.byType(SystemInfoPanel), findsNothing);
    // Selecting a feature closes the overlay panel.
    expect(find.byIcon(Icons.menu), findsOneWidget);
  });

  testWidgets('selecting settings shows the settings panel and appbar', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('feature-panel-page-down')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsPanel), findsOneWidget);
    expect(find.byType(VulnerabilitiesPanel), findsNothing);
    expect(find.byType(SystemInfoPanel), findsNothing);
    expect(find.text('General'), findsOneWidget);
    expect(find.text('Ajustes'), findsOneWidget);
    expect(
      tester
          .widget<Icon>(
            find.byKey(const ValueKey<String>('settings-section-icon')),
          )
          .icon,
      Icons.tune,
    );
    expect(find.byKey(const ValueKey<String>('settings-save')), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('settings-prev-section')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('settings-next-section')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('settings-tab-general')), findsNothing);
    expect(find.byKey(const Key('settings-tab-modules')), findsNothing);
  });

  testWidgets('settings appbar cycles sections, saves and restarts', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeSettingsService();
    final lifecycle = FakeAppLifecycle();
    _registerFakeIoc(settingsService: service, lifecycle: lifecycle);
    final shellCubit = AppShellCubit(appLifecycle: lifecycle)
      ..select(FeatureOption.settings)
      ..togglePanel();
    await tester.pumpWidget(_shell(cubit: shellCubit));
    await tester.pumpAndSettle();

    expect(find.text('General'), findsOneWidget);
    expect(find.text('Ajustes'), findsOneWidget);
    expect(find.text('Bettercap'), findsNothing);
    expect(
      tester
          .widget<Icon>(
            find.byKey(const ValueKey<String>('settings-section-icon')),
          )
          .icon,
      Icons.tune,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-next-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dispositivos de confianza'), findsOneWidget);
    expect(
      tester
          .widget<Icon>(
            find.byKey(const ValueKey<String>('settings-section-icon')),
          )
          .icon,
      Icons.verified_user_outlined,
    );
    expect(find.byKey(const ValueKey<String>('settings-save')), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-next-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bettercap'), findsOneWidget);
    expect(find.text('Descubrimiento de hosts'), findsOneWidget);
    expect(
      tester
          .widget<Icon>(
            find.byKey(const ValueKey<String>('settings-section-icon')),
          )
          .icon,
      Icons.radar_outlined,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-next-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('OpenVAS'), findsOneWidget);
    expect(find.text('Servidor de vulnerabilidades'), findsOneWidget);
    expect(
      tester
          .widget<Icon>(
            find.byKey(const ValueKey<String>('settings-section-icon')),
          )
          .icon,
      Icons.dns_outlined,
    );
    expect(find.byKey(const ValueKey<String>('settings-save')), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-next-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Control remoto'), findsOneWidget);
    await tester.tap(find.text('Bluetooth'));
    await tester.pumpAndSettle();
    expect(find.text('Terminal por Bluetooth'), findsWidgets);
    expect(
      tester
          .widget<Icon>(
            find.byKey(const ValueKey<String>('settings-section-icon')),
          )
          .icon,
      Icons.bluetooth,
    );
    expect(find.byKey(const ValueKey<String>('settings-save')), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-next-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Puerto único USB'), findsWidgets);
    expect(
      tester
          .widget<Icon>(
            find.byKey(const ValueKey<String>('settings-section-icon')),
          )
          .icon,
      Icons.usb,
    );
    expect(find.byKey(const ValueKey<String>('settings-save')), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-next-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('General'), findsOneWidget);
    expect(find.text('Terminal por Bluetooth'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-prev-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Puerto único USB'), findsWidgets);
    expect(
      tester
          .widget<Icon>(
            find.byKey(const ValueKey<String>('settings-section-icon')),
          )
          .icon,
      Icons.usb,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-prev-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Control remoto'), findsOneWidget);
    await tester.tap(find.text('Bluetooth'));
    await tester.pumpAndSettle();
    expect(find.text('Terminal por Bluetooth'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-prev-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('OpenVAS'), findsOneWidget);
    expect(find.text('Servidor de vulnerabilidades'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-prev-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bettercap'), findsOneWidget);
    expect(find.text('Descubrimiento de hosts'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-prev-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dispositivos de confianza'), findsOneWidget);
    expect(
      tester
          .widget<Icon>(
            find.byKey(const ValueKey<String>('settings-section-icon')),
          )
          .icon,
      Icons.verified_user_outlined,
    );
    expect(find.byKey(const ValueKey<String>('settings-save')), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('settings-prev-section')),
    );
    await tester.pumpAndSettle();

    expect(find.text('General'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('settings-save')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey<String>('settings-save')));
    await tester.pumpAndSettle();

    expect(service.saveCalls, 1);
    expect(find.text('Reinicio necesario'), findsOneWidget);
    expect(
      find.text('Ajustes guardados. Reinicia para aplicarlos.'),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('settings-restart-now')));
    await tester.pumpAndSettle();
    expect(lifecycle.closeCalls, 1);
    expect(find.text('Reinicio necesario'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Salir from the header dial requests the app to close', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final powerService = _FakePowerService();
    _registerFakeIoc();
    final lifecycle = FakeAppLifecycle();
    await tester.pumpWidget(
      _shell(
        cubit: AppShellCubit(appLifecycle: lifecycle),
        powerCubit: PowerCubit(service: powerService),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('power-dial')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('power-action-exit')));
    await tester.pumpAndSettle();

    expect(lifecycle.closeCalls, 1);
    expect(powerService.actions, isEmpty);
  });

  testWidgets('Apagar from the header dial requests a shutdown', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final powerService = _FakePowerService();
    final powerCubit = PowerCubit(service: powerService);
    _registerFakeIoc();
    await tester.pumpWidget(_shell(powerCubit: powerCubit));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('power-dial')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('power-action-shutdown')),
    );
    await tester.pumpAndSettle();

    expect(powerService.actions, [PowerAction.shutdown]);
    expect(powerCubit.state, const PowerRunning(PowerAction.shutdown));
  });

  testWidgets('Reiniciar app from the header dial restarts the service', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final powerService = _FakePowerService();
    final powerCubit = PowerCubit(service: powerService);
    _registerFakeIoc();
    await tester.pumpWidget(_shell(powerCubit: powerCubit));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('power-dial')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('power-action-restart-app')),
    );
    await tester.pumpAndSettle();

    expect(powerService.actions, [PowerAction.restartApp]);
    expect(powerCubit.state, const PowerIdle());
  });

  testWidgets('Reiniciar dispositivo from the header dial requests a reboot', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final powerService = _FakePowerService();
    final powerCubit = PowerCubit(service: powerService);
    _registerFakeIoc();
    await tester.pumpWidget(_shell(powerCubit: powerCubit));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('power-dial')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('power-action-reboot')));
    await tester.pumpAndSettle();

    expect(powerService.actions, [PowerAction.reboot]);
    expect(powerCubit.state, const PowerRunning(PowerAction.reboot));
  });

  testWidgets('480x320 compact layout renders without overflow', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SystemInfoPanel), findsOneWidget);
    expect(find.text('Sistema operativo:'), findsOneWidget);
    expect(find.text('Raspbian GNU/Linux 12'), findsOneWidget);
    expect(find.text('Escaneo de redes'), findsOneWidget);
  });

  testWidgets('closing the compact panel leaves the full width for content', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.chevron_left), findsNothing);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.text('Inicio'), findsOneWidget);

    final menuCenter = tester.getCenter(find.byIcon(Icons.menu));
    expect(menuCenter.dx, lessThanOrEqualTo(50));
    expect(menuCenter.dy, lessThanOrEqualTo(50));
  });

  testWidgets('tapping outside the compact panel closes it', (tester) async {
    setViewport(tester, const Size(480, 320));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(470, 160));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left), findsNothing);
  });

  testWidgets('selecting network scan shows the Nmap feature', (tester) async {
    setViewport(tester, const Size(1024, 768));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Escaneo de redes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Escaneo de redes'), findsOneWidget);
    expect(find.text('Paso 1/5 · Objetivo'), findsOneWidget);
    expect(find.byType(NmapPanel), findsOneWidget);
    expect(find.text('Objetivo del escaneo'), findsOneWidget);
  });

  testWidgets('app bar navigates Nmap steps with compact controls', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Escaneo de redes'));
    await tester.pumpAndSettle();

    final back = tester.widget<DdIconButton>(
      find.widgetWithIcon(DdIconButton, Icons.chevron_left),
    );
    final next = tester.widget<DdIconButton>(
      find.widgetWithIcon(DdIconButton, Icons.chevron_right),
    );
    expect(back.size, 40);
    expect(next.size, 40);
    expect(back.onPressed, isNull);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('Paso 2/5 · Escaneo'), findsOneWidget);
    expect(find.text('Técnica de escaneo'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('Paso 1/5 · Objetivo'), findsOneWidget);
  });

  testWidgets('leaving Nmap disposes its cubit and feature', (tester) async {
    setViewport(tester, const Size(1024, 768));
    _registerFakeIoc();
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Escaneo de redes'));
    await tester.pumpAndSettle();
    expect(find.byType(NmapPanel), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vulnerabilidades'));
    await tester.pumpAndSettle();

    expect(find.byType(NmapPanel), findsNothing);
    expect(find.byType(VulnerabilitiesPanel), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);
  });

  testWidgets('groups result controls in the app bar speed dial', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final nmapCubit = await _finishedCubit();
    final lifecycle = FakeAppLifecycle();
    _registerFakeIoc(nmapCubit: nmapCubit);
    await tester.pumpWidget(
      _shell(cubit: AppShellCubit(appLifecycle: lifecycle)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Escaneo de redes'));
    await tester.pumpAndSettle();

    expect(nmapCubit.state.view, NmapResultView.results);
    expect(find.textContaining('1/2 · 10.0.0.1'), findsOneWidget);
    expect(find.byIcon(Icons.apps), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
    expect(find.byIcon(Icons.article_outlined), findsNothing);
    expect(find.byIcon(Icons.view_list), findsNothing);
    expect(find.byIcon(Icons.hub_outlined), findsNothing);

    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byIcon(Icons.article_outlined), findsOneWidget);
    expect(find.byIcon(Icons.view_list), findsOneWidget);
    expect(find.byIcon(Icons.hub_outlined), findsOneWidget);
    expect(find.byIcon(Icons.power_settings_new), findsOneWidget);

    await tester.tap(find.byIcon(Icons.hub_outlined));
    await tester.pumpAndSettle();
    expect(nmapCubit.state.resultPane, NmapResultPane.topology);
    expect(find.text('Tú'), findsOneWidget);
    expect(find.byIcon(Icons.apps), findsOneWidget);

    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.view_list));
    await tester.pumpAndSettle();
    expect(nmapCubit.state.resultPane, NmapResultPane.list);
    expect(find.text('router.local'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.article_outlined));
    await tester.pumpAndSettle();
    expect(nmapCubit.state.view, NmapResultView.console);
    expect(find.textContaining('Ejecutando'), findsNothing);
    expect(find.text('Completado'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.insights_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.insights_outlined));
    await tester.pumpAndSettle();
    expect(nmapCubit.state.view, NmapResultView.results);

    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.power_settings_new));
    await tester.pumpAndSettle();
    expect(lifecycle.closeCalls, 1);
    expect(find.byIcon(Icons.apps), findsOneWidget);
  });

  testWidgets('app bar host arrows navigate and open the detail', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final nmapCubit = await _finishedCubit();
    _registerFakeIoc(nmapCubit: nmapCubit);
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Escaneo de redes'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.textContaining('2/2 · 10.0.0.2'), findsOneWidget);

    await tester.tap(find.text('10.0.0.2'));
    await tester.pumpAndSettle();
    expect(nmapCubit.state.hostDetailOpen, isTrue);
    expect(find.text('Resumen'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.textContaining('1/2 · 10.0.0.1'), findsOneWidget);
    expect(nmapCubit.state.hostDetailOpen, isTrue);

    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.view_list));
    await tester.pumpAndSettle();
    expect(nmapCubit.state.hostDetailOpen, isFalse);
    expect(find.text('router.local'), findsOneWidget);
  });

  testWidgets('shows the compact running bar with an icon-only stop', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final (nmapCubit, handle) = await _runningCubit();
    _registerFakeIoc(nmapCubit: nmapCubit);
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Escaneo de redes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.textContaining('Ejecutando… · 10.0.0.0/24'), findsOneWidget);
    expect(find.byIcon(Icons.stop), findsOneWidget);
    expect(find.text('Detener'), findsNothing);
    expect(find.byIcon(Icons.power_settings_new), findsOneWidget);
    expect(find.byIcon(Icons.apps), findsNothing);

    await handle.finish(0);
    await tester.pump();
  });

  testWidgets('renders down and unknown host status dots', (tester) async {
    setViewport(tester, const Size(480, 320));
    final nmapCubit = await _finishedCubit(
      report: const NmapScanReport(
        hosts: [
          NmapHost(address: '10.0.0.8', status: NmapHostStatus.down),
          NmapHost(address: '10.0.0.9', status: NmapHostStatus.unknown),
        ],
      ),
    );
    _registerFakeIoc(nmapCubit: nmapCubit);
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Escaneo de redes'));
    await tester.pumpAndSettle();

    expect(_statusSemantics('Caído'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(_statusSemantics('Desconocido'), findsOneWidget);
  });

  testWidgets('hides the shell header inside the history detail', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final nmapCubit = await _finishedCubit();
    final historyCubit = NmapHistoryCubit(
      service: FakeNmapHistoryService()
        ..historyOutput = GetNmapHistorySuccess([sampleScanRecord()]),
    );
    _registerFakeIoc(nmapCubit: nmapCubit, historyCubit: historyCubit);
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.menu), findsOneWidget);

    await tester.tap(find.text('10.0.0.0/24'));
    await tester.pumpAndSettle();
    expect(find.text('Historial'), findsNothing);
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.text('Historial'), findsOneWidget);
  });

  testWidgets('rescans a host from the history detail', (tester) async {
    setViewport(tester, const Size(480, 320));
    final nmapCubit = NmapCubit(
      service: FakeNmapService(),
      builder: const NmapCommandBuilder(),
      reportParser: const NmapReportParser(),
      historyService: FakeNmapHistoryService(),
    );
    final historyCubit = NmapHistoryCubit(
      service: FakeNmapHistoryService()
        ..historyOutput = GetNmapHistorySuccess([sampleScanRecord()]),
    );
    _registerFakeIoc(nmapCubit: nmapCubit, historyCubit: historyCubit);
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10.0.0.0/24'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('router.local'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Repetir escaneo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Repetir escaneo'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Escanear este host de nuevo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escanear este host de nuevo'));
    await tester.pumpAndSettle();

    expect(nmapCubit.state.config.targets, '10.0.0.1');
    expect(nmapCubit.state.step, NmapStep.target);
    expect(find.text('Objetivo del escaneo'), findsOneWidget);
    expect(find.text('10.0.0.1'), findsWidgets);
  });

  testWidgets('applies a scan suggestion from the history detail', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final nmapCubit = NmapCubit(
      service: FakeNmapService(),
      builder: const NmapCommandBuilder(),
      reportParser: const NmapReportParser(),
      historyService: FakeNmapHistoryService(),
    );
    final historyCubit = NmapHistoryCubit(
      service: FakeNmapHistoryService()
        ..historyOutput = GetNmapHistorySuccess([sampleScanRecord()]),
    );
    _registerFakeIoc(nmapCubit: nmapCubit, historyCubit: historyCubit);
    await tester.pumpWidget(_shell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10.0.0.0/24'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('router.local'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Repetir escaneo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Repetir escaneo'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Vulnerabilidades'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vulnerabilidades'));
    await tester.pumpAndSettle();

    expect(nmapCubit.state.step, NmapStep.confirm);
    expect(nmapCubit.state.config.targets, '10.0.0.1');
    expect(nmapCubit.state.config.scriptCategories, {NmapScriptCategory.vuln});
    expect(find.text('Comando a ejecutar'), findsOneWidget);
  });

  testWidgets('compact panel pages its features with up/down buttons', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    _registerFakeIoc();
    final cubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.settings);
    await tester.pumpWidget(_shell(cubit: cubit));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('1/4'), findsOneWidget);
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Captura de handshakes'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('feature-panel-page-down')),
    );
    await tester.pumpAndSettle();
    expect(find.text('2/4'), findsOneWidget);
    expect(find.text('Captura de handshakes'), findsOneWidget);
    expect(find.text('Ajustes'), findsWidgets);

    await tester.tap(
      find.byKey(const ValueKey<String>('feature-panel-page-up')),
    );
    await tester.pumpAndSettle();
    expect(find.text('1/4'), findsOneWidget);
  });

  testWidgets('renders the own WiFi hotspot inside remote control settings', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    _registerFakeIoc();
    final cubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.settings)
      ..togglePanel();
    await tester.pumpWidget(_shell(cubit: cubit));
    await tester.pumpAndSettle();

    for (var i = 0; i < 4; i++) {
      await tester.tap(
        find.byKey(const ValueKey<String>('settings-next-section')),
      );
      await tester.pumpAndSettle();
    }

    expect(find.text('Control remoto'), findsOneWidget);
    expect(find.byType(HotspotPanel), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('hotspot-qr')), findsOneWidget);
  });
}
