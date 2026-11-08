import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/field_control_section.dart';
import 'package:dry_devil/modules/field_control/services/field_control/i_field_control_service.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/remote_access_section.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_cubit.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/remote_control_section.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_api_status.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/i_remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/stop/stop_remote_access_input.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_cubit.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_state.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/settings_panel.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/widgets/bettercap_module_section.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';
import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';
import 'package:dry_devil/modules/settings/services/settings/i_settings_service.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_output.dart';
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

import '../../field_control/field_control_test_helpers.dart';
import '../../../test_helpers.dart';

final class _FakeSettingsService implements ISettingsService {
  LoadSettingsOutput loadResult = const LoadSettingsSuccess(
    AppSettings.defaults,
  );
  List<DirectoryEntry> directories = const <DirectoryEntry>[];
  bool writable = true;
  AppError? saveError;
  Completer<void>? loadGate;
  Completer<void>? saveGate;
  String parentResult = '/';

  int loadCalls = 0;
  int saveCalls = 0;
  int parentCalls = 0;
  String? lastListPath;
  String? lastParentPath;

  @override
  Future<LoadSettingsOutput> load(LoadSettingsInput input) async {
    loadCalls++;
    final gate = loadGate;
    if (gate != null) await gate.future;
    return loadResult;
  }

  @override
  Future<ListDirectoriesOutput> listDirectories(
    ListDirectoriesInput input,
  ) async {
    lastListPath = input.path;
    return ListDirectoriesSuccess(path: input.path, directories: directories);
  }

  @override
  Future<CheckWritableOutput> checkWritable(CheckWritableInput input) async =>
      CheckWritableSuccess(writable);

  @override
  Future<SaveSettingsOutput> save(SaveSettingsInput input) async {
    saveCalls++;
    final gate = saveGate;
    if (gate != null) await gate.future;
    final error = saveError;
    if (error != null) return SaveSettingsFailed(error);
    return SaveSettingsSuccess(settings: input.settings, persisted: true);
  }

  @override
  String parentOf(String path) {
    parentCalls++;
    lastParentPath = path;
    return parentResult;
  }
}

final class _FakeRemoteRuntime implements IRemoteAccessRuntime {
  @override
  Future<RemoteApiStatusOutput> status(RemoteApiStatusInput input) async =>
      const RemoteApiStatusSuccess(RemoteApiStatus());

  @override
  Future<RemoteApiStatusOutput> apply(ApplyRemoteAccessInput input) async =>
      const RemoteApiStatusSuccess(RemoteApiStatus());

  @override
  Future<RemoteApiStatusOutput> stop(StopRemoteAccessInput input) async =>
      const RemoteApiStatusSuccess(RemoteApiStatus());
}

const AppSettings _configuredSettings = AppSettings(
  logDirectory: '/var/log/app',
  logLevel: AppLogLevel.warning,
  debugHttpEnabled: true,
  debugHttpPort: 8080,
);

const DirectoryEntry _nginxEntry = DirectoryEntry(
  name: 'nginx',
  path: '/var/log/app/nginx',
);

const HotspotConfig _hotspotConfig = HotspotConfig(
  ssid: 'dry-devil',
  password: 'password123',
);
const HotspotStatus _hotspotStatus = HotspotStatus(
  running: false,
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

SettingsCubit _buildCubit(
  _FakeSettingsService service, {
  FakeAppLifecycle? lifecycle,
}) {
  final cubit = SettingsCubit(
    service: service,
    lifecycle: lifecycle ?? FakeAppLifecycle(),
  );
  addTearDown(cubit.close);
  return cubit;
}

Future<void> _pump(WidgetTester tester, SettingsCubit cubit) async {
  await tester.pumpWidget(wrap(SettingsPanel(cubit: cubit, ownsCubit: false)));
  await tester.pumpAndSettle();
}

Future<void> _expand(WidgetTester tester, String title) async {
  final finder = find.text(title);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

DdButton _button(WidgetTester tester, Key key) =>
    tester.widget<DdButton>(find.byKey(key));

void main() {
  testWidgets('shows progress until the settings load', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeSettingsService()..loadGate = Completer<void>();
    final cubit = _buildCubit(service);

    await tester.pumpWidget(
      wrap(SettingsPanel(cubit: cubit, ownsCubit: false)),
    );
    await tester.pump();

    expect(find.byType(DdProgress), findsOneWidget);
    expect(find.text('Cargando ajustes…'), findsOneWidget);

    service.loadGate!.complete();
    await tester.pumpAndSettle();

    expect(find.byType(DdProgress), findsNothing);
    expect(service.loadCalls, 1);
  });

  testWidgets('renders the loaded settings', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeSettingsService()
      ..loadResult = const LoadSettingsSuccess(_configuredSettings)
      ..directories = const <DirectoryEntry>[_nginxEntry];
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    expect(find.text('warning'), findsOneWidget);
    expect(find.text('Puerto 8080'), findsOneWidget);

    await _expand(tester, 'Nivel de log');
    expect(
      _button(tester, const Key('settings-level-warning')).selected,
      isTrue,
    );
    expect(
      _button(tester, const Key('settings-level-debug')).selected,
      isFalse,
    );

    await _expand(tester, 'Consola de depuración');
    expect(
      _button(tester, const Key('settings-debug-toggle')).selected,
      isTrue,
    );
    expect(_button(tester, const Key('settings-port-8080')).selected, isTrue);
    expect(find.text('Consola activa'), findsOneWidget);

    await _expand(tester, 'Directorio de logs');
    expect(find.text('Escribible'), findsOneWidget);
    expect(find.text('/var/log/app'), findsWidgets);
    expect(find.text('nginx'), findsOneWidget);
  });

  testWidgets('starts on the general section with only its content', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(_FakeSettingsService());

    await _pump(tester, cubit);

    expect(cubit.state.section, SettingsSection.general);
    expect(find.text('Nivel de log'), findsOneWidget);
    expect(find.text('Consola de depuración'), findsOneWidget);
    expect(find.text('Directorio de logs'), findsOneWidget);
    expect(find.byType(BettercapModuleSection), findsNothing);
    expect(find.byKey(const Key('settings-tab-general')), findsNothing);
    expect(find.byKey(const Key('settings-tab-modules')), findsNothing);
  });

  testWidgets('shows the active section selected through the cubit', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(_FakeSettingsService());

    await _pump(tester, cubit);

    cubit.selectSection(SettingsSection.bettercap);
    await tester.pumpAndSettle();

    expect(find.byType(BettercapModuleSection), findsOneWidget);
    expect(find.text('Sin ayuda Nmap'), findsOneWidget);
    expect(find.text('Nivel 1 · Ping sweep'), findsOneWidget);
    expect(find.text('Nivel 2 · NetBIOS/mDNS'), findsOneWidget);
    expect(find.text('Nivel de log'), findsNothing);
    expect(find.text('Consola de depuración'), findsNothing);
    expect(find.text('Directorio de logs'), findsNothing);

    cubit.selectSection(SettingsSection.general);
    await tester.pumpAndSettle();

    expect(find.byType(BettercapModuleSection), findsNothing);
    expect(find.text('Nivel de log'), findsOneWidget);
  });

  testWidgets('renders the remote control section', (tester) async {
    setViewport(tester, const Size(480, 320));
    final injector = Injector();
    IoCManager.registerDependencies(injector: injector);
    addTearDown(IoCManager.reset);
    injector.registerFactory<RemoteControlCubit>(
      () => RemoteControlCubit(service: FakeBtShellService()),
    );
    injector.registerSingleton<IRemoteAccessRuntime>(_FakeRemoteRuntime());
    injector.registerSingleton<IFieldControlService>(FakeFieldControlService());
    injector.registerSingleton<IHotspotService>(_FakeHotspotService());
    final cubit = _buildCubit(_FakeSettingsService());

    await _pump(tester, cubit);
    cubit.selectSection(SettingsSection.remoteControl);
    await tester.pumpAndSettle();

    await _expand(tester, 'Bluetooth');

    expect(find.byType(FieldControlSection), findsOneWidget);
    expect(find.byType(RemoteControlSection), findsOneWidget);
    expect(find.byType(RemoteAccessSection), findsOneWidget);
    expect(find.byType(HotspotPanel), findsOneWidget);
    expect(find.text('Servicios del equipo'), findsOneWidget);
    expect(find.text('Terminal por Bluetooth'), findsNWidgets(2));
    expect(find.text('API por WiFi'), findsOneWidget);
    expect(find.text('Inactiva'), findsOneWidget);
    expect(find.text('Nivel de log'), findsNothing);
  });

  testWidgets('shows the Bettercap levels and their descriptions', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(_FakeSettingsService());

    await _pump(tester, cubit);
    cubit.selectSection(SettingsSection.bettercap);
    await tester.pumpAndSettle();

    for (final option in NmapAssistLevel.values) {
      expect(
        _button(tester, Key('settings-nmap-assist-${option.value}')).label,
        option.label,
      );
    }
    expect(
      _button(tester, const Key('settings-nmap-assist-1')).selected,
      isTrue,
    );
    expect(find.text(NmapAssistLevel.pingSweep.description), findsOneWidget);
    expect(find.text(NmapAssistLevel.deepNames.description), findsOneWidget);
    // The off level is self-explanatory: its description is not rendered.
    expect(find.text(NmapAssistLevel.off.description), findsNothing);
    // The section body is flat: no expansion panel, intro or trailing note.
    expect(find.byType(DdExpansionPanel), findsNothing);
    expect(
      find.textContaining('Bettercap siempre descubre primero'),
      findsNothing,
    );
    expect(find.textContaining('Los cambios se aplican'), findsNothing);
    expect(find.byType(DdAlert), findsNothing);
  });

  testWidgets('picks the Nmap level from the Bettercap section', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(_FakeSettingsService());

    await _pump(tester, cubit);
    cubit.selectSection(SettingsSection.bettercap);
    await tester.pumpAndSettle();

    await _tapKey(tester, const Key('settings-nmap-assist-2'));
    expect(
      cubit.state.settings.bettercapNmapAssistLevel,
      NmapAssistLevel.deepNames,
    );
    expect(
      _button(tester, const Key('settings-nmap-assist-2')).selected,
      isTrue,
    );
    expect(find.byType(DdAlert), findsNothing);

    await _tapKey(tester, const Key('settings-nmap-assist-0'));
    expect(cubit.state.settings.bettercapNmapAssistLevel, NmapAssistLevel.off);
    expect(
      _button(tester, const Key('settings-nmap-assist-0')).selected,
      isTrue,
    );
    expect(find.byType(DdAlert), findsNothing);
  });

  testWidgets('edits level, toggle and port with touch controls', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeSettingsService()
      ..loadResult = const LoadSettingsSuccess(AppSettings.defaults);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    await _expand(tester, 'Nivel de log');
    await _tapKey(tester, const Key('settings-level-debug'));
    expect(cubit.state.settings.logLevel, AppLogLevel.debug);
    expect(_button(tester, const Key('settings-level-debug')).selected, isTrue);

    await _expand(tester, 'Consola de depuración');
    expect(
      find.text('El puerto 80 requiere root (el servicio .deb lo es).'),
      findsOneWidget,
    );
    expect(find.text('Consola desactivada'), findsOneWidget);

    await _tapKey(tester, const Key('settings-port-8080'));
    expect(cubit.state.settings.debugHttpPort, 8080);

    await _tapKey(tester, const Key('settings-port-up'));
    expect(cubit.state.settings.debugHttpPort, 8081);

    await _tapKey(tester, const Key('settings-port-down'));
    expect(cubit.state.settings.debugHttpPort, 8080);

    await _tapKey(tester, const Key('settings-debug-toggle'));
    expect(cubit.state.settings.debugHttpEnabled, isTrue);
    expect(find.text('Consola activa'), findsOneWidget);
  });

  testWidgets('navigates directories, selects one and resets the default', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeSettingsService()
      ..loadResult = const LoadSettingsSuccess(_configuredSettings)
      ..directories = const <DirectoryEntry>[_nginxEntry]
      ..parentResult = '/var/log';
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await _expand(tester, 'Directorio de logs');

    await _tapKey(tester, const Key('settings-dir-/var/log/app/nginx'));
    expect(service.lastListPath, '/var/log/app/nginx');
    expect(cubit.state.browsePath, '/var/log/app/nginx');

    await _tapKey(tester, const Key('settings-dir-up'));
    expect(service.parentCalls, 1);
    expect(service.lastParentPath, '/var/log/app/nginx');
    expect(cubit.state.browsePath, '/var/log');

    await _tapKey(tester, const Key('settings-dir-select'));
    expect(cubit.state.settings.logDirectory, '/var/log');

    await _tapKey(tester, const Key('settings-log-reset'));
    expect(cubit.state.settings.logDirectory, isNull);
    expect(_button(tester, const Key('settings-log-reset')).onPressed, isNull);
  });

  testWidgets('shows the restart popup after saving and restarts', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final lifecycle = FakeAppLifecycle();
    final service = _FakeSettingsService()
      ..loadResult = const LoadSettingsSuccess(AppSettings.defaults);
    final cubit = _buildCubit(service, lifecycle: lifecycle);

    await _pump(tester, cubit);
    expect(find.byKey(const Key('settings-save')), findsNothing);

    await cubit.save();
    await tester.pumpAndSettle();

    expect(service.saveCalls, 1);
    expect(find.text('Reinicio necesario'), findsOneWidget);
    expect(find.byKey(const Key('settings-restart-now')), findsOneWidget);
    expect(find.byKey(const Key('settings-restart-later')), findsOneWidget);
    expect(
      find.text('Ajustes guardados. Reinicia para aplicarlos.'),
      findsNothing,
    );
    expect(find.byKey(const Key('settings-restart')), findsNothing);

    await _tapKey(tester, const Key('settings-restart-now'));
    expect(lifecycle.closeCalls, 1);
    expect(find.text('Reinicio necesario'), findsNothing);
  });

  testWidgets('dismisses the restart popup with later without restarting', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final lifecycle = FakeAppLifecycle();
    final service = _FakeSettingsService()
      ..loadResult = const LoadSettingsSuccess(AppSettings.defaults);
    final cubit = _buildCubit(service, lifecycle: lifecycle);

    await _pump(tester, cubit);
    await cubit.save();
    await tester.pumpAndSettle();

    expect(find.text('Reinicio necesario'), findsOneWidget);

    await _tapKey(tester, const Key('settings-restart-later'));
    expect(lifecycle.closeCalls, 0);
    expect(find.text('Reinicio necesario'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('Reinicio necesario'), findsNothing);
  });

  testWidgets('shows the save error in an alert', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeSettingsService()
      ..saveError = const CouldNotExecute('settings_save_failed');
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await cubit.save();
    await tester.pumpAndSettle();

    expect(find.byType(DdAlert), findsOneWidget);
    expect(find.text('settings_save_failed'), findsOneWidget);
  });

  testWidgets('disables select when not writable and up at the root', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeSettingsService()
      ..loadResult = const LoadSettingsSuccess(AppSettings(logDirectory: '/'))
      ..writable = false;
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await _expand(tester, 'Directorio de logs');

    expect(find.text('No escribible'), findsOneWidget);
    expect(_button(tester, const Key('settings-dir-select')).onPressed, isNull);
    expect(_button(tester, const Key('settings-dir-up')).onPressed, isNull);
  });

  testWidgets('does not overflow the 480x320 screen', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeSettingsService()
      ..loadResult = const LoadSettingsSuccess(_configuredSettings)
      ..directories = const <DirectoryEntry>[
        DirectoryEntry(name: 'alpha', path: '/var/log/app/alpha'),
        DirectoryEntry(name: 'beta', path: '/var/log/app/beta'),
      ];
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await _expand(tester, 'Nivel de log');
    await _expand(tester, 'Consola de depuración');
    await _expand(tester, 'Directorio de logs');

    await tester.ensureVisible(
      find.byKey(const Key('settings-dir-/var/log/app/beta')),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'fits the Bettercap section on the compact screen without scrolling',
    (tester) async {
      setViewport(tester, const Size(480, 320));
      final cubit = _buildCubit(_FakeSettingsService());

      await _pump(tester, cubit);
      cubit.selectSection(SettingsSection.bettercap);
      await tester.pumpAndSettle();

      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      expect(position.maxScrollExtent, 0);
      expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
      expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);

      await _tapKey(tester, const Key('settings-nmap-assist-2'));

      expect(find.text(NmapAssistLevel.deepNames.description), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shows the empty directory state', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeSettingsService()
      ..loadResult = const LoadSettingsSuccess(AppSettings.defaults);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await _expand(tester, 'Directorio de logs');

    expect(find.text('Sin subcarpetas'), findsOneWidget);
    expect(_button(tester, const Key('settings-log-reset')).onPressed, isNull);
  });

  testWidgets('shows the saving state until the store answers', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeSettingsService()..saveGate = Completer<void>();
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    final pending = cubit.save();
    await tester.pump();
    await tester.pump();

    expect(find.text('Guardando…'), findsOneWidget);
    expect(find.byKey(const Key('settings-save')), findsNothing);

    service.saveGate!.complete();
    await pending;
    await tester.pumpAndSettle();

    expect(find.text('Guardando…'), findsNothing);
  });

  testWidgets('closes an owned cubit on dispose', (tester) async {
    final cubit = SettingsCubit(
      service: _FakeSettingsService(),
      lifecycle: FakeAppLifecycle(),
    );

    await tester.pumpWidget(wrap(SettingsPanel(cubit: cubit)));
    await tester.pumpAndSettle();
    expect(cubit.isClosed, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(cubit.isClosed, isTrue);
  });
}
