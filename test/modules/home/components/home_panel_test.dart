import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/home/components/home_panel/home_panel.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';

import '../../../test_helpers.dart';
import '../../software/software_test_helpers.dart';

void main() {
  testWidgets('shows software requirements and system information', (
    tester,
  ) async {
    final systemCubit = SystemInfoCubit(
      service: FakeSystemInfoService(GetSystemInfoSuccess(buildSystemInfo())),
    );
    final softwareCubit = SoftwareRequirementsCubit(
      service: FakeSoftwareService(),
    );
    addTearDown(systemCubit.close);
    addTearDown(softwareCubit.close);

    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 600,
          child: HomePanel(
            systemInfoCubit: systemCubit,
            softwareCubit: softwareCubit,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Software requerido'), findsOneWidget);
    expect(
      find.text('Todo el software requerido está instalado.'),
      findsOneWidget,
    );
    expect(find.text('Sistema operativo'), findsOneWidget);
    expect(find.text('Raspbian GNU/Linux 12'), findsOneWidget);
  });

  testWidgets('renders while system information is still loading', (
    tester,
  ) async {
    final systemCompleter = Completer<GetSystemInfoOutput>();
    final systemCubit = SystemInfoCubit(
      service: CompleterSystemInfoService(systemCompleter),
    );
    final softwareCubit = SoftwareRequirementsCubit(
      service: FakeSoftwareService(),
    );
    addTearDown(systemCubit.close);
    addTearDown(softwareCubit.close);

    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 600,
          child: HomePanel(
            systemInfoCubit: systemCubit,
            softwareCubit: softwareCubit,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    systemCompleter.complete(GetSystemInfoSuccess(buildSystemInfo()));
    await tester.pump();
  });
}
