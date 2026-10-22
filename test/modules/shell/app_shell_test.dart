import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/system_info_panel.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/shell/components/app_shell/app_shell.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/shell/components/coming_soon/coming_soon.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/nmap_panel.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/nmap_history_panel.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_cubit.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';
import 'package:dry_devil/modules/shell/entities/feature_option.dart';

import '../nmap/nmap_test_helpers.dart';

import '../../test_helpers.dart';

void _registerFakeIoc() {
  final injector = Injector();
  IoCManager.registerDependencies(injector: injector);
  injector.registerFactory<SystemInfoCubit>(
    () => SystemInfoCubit(
      service: FakeSystemInfoService(GetSystemInfoSuccess(buildSystemInfo())),
    ),
  );
  injector.registerFactory<NmapCubit>(
    () => NmapCubit(
      service: FakeNmapService(),
      builder: const NmapCommandBuilder(),
      reportParser: const NmapReportParser(),
      historyService: FakeNmapHistoryService(),
    ),
  );
  injector.registerFactory<NmapHistoryCubit>(
    () => NmapHistoryCubit(
      service: FakeNmapHistoryService()
        ..historyOutput = const GetNmapHistorySuccess([]),
    ),
  );
}

Widget _shell({AppShellCubit? cubit}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: AppShell(
      cubit: cubit ?? AppShellCubit(appLifecycle: FakeAppLifecycle()),
    ),
  );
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

    await tester.tap(find.text('Vulnerabilidades'));
    await tester.pumpAndSettle();

    expect(find.byType(ComingSoon), findsOneWidget);
    expect(find.byType(SystemInfoPanel), findsNothing);
    // Selecting a feature closes the overlay panel.
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left), findsNothing);
  });

  testWidgets('tapping the close button requests the app to close', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    _registerFakeIoc();
    final lifecycle = FakeAppLifecycle();
    await tester.pumpWidget(
      _shell(cubit: AppShellCubit(appLifecycle: lifecycle)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.power_settings_new));

    expect(lifecycle.closeCalls, 1);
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
    expect(find.byType(ComingSoon), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);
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
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Captura de handshakes'), findsNothing);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    expect(find.text('Captura de handshakes'), findsOneWidget);
    expect(find.text('Ajustes'), findsWidgets);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
  });
}
