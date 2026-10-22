import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/app.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';

import 'modules/software/software_test_helpers.dart';
import 'test_helpers.dart';

void main() {
  testWidgets('renders the shell with the home content', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final injector = Injector();
    IoCManager.registerDependencies(injector: injector);
    injector.registerFactory<SystemInfoCubit>(
      () => SystemInfoCubit(
        service: FakeSystemInfoService(GetSystemInfoSuccess(buildSystemInfo())),
      ),
    );
    injector.registerFactory<SoftwareRequirementsCubit>(
      () => SoftwareRequirementsCubit(service: FakeSoftwareService()),
    );

    await tester.pumpWidget(const DryDevilApp());
    await tester.pumpAndSettle();

    expect(find.text('Escaneo de redes'), findsOneWidget);
    expect(find.text('Captura de handshakes'), findsOneWidget);
    expect(find.text('Sistema operativo'), findsOneWidget);
    expect(find.text('Raspbian GNU/Linux 12'), findsOneWidget);
  });
}
