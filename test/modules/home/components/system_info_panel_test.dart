import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/system_info_panel.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

import '../../../test_helpers.dart';

void main() {
  testWidgets('shows progress while loading', (tester) async {
    final completer = Completer<GetSystemInfoOutput>();
    final cubit = SystemInfoCubit(
      service: CompleterSystemInfoService(completer),
    );

    await tester.pumpWidget(wrap(SystemInfoPanel(cubit: cubit)));
    await tester.pump();

    expect(find.byType(DdProgress), findsOneWidget);

    completer.complete(GetSystemInfoSuccess(buildSystemInfo()));
    await tester.pumpAndSettle();
  });

  testWidgets('renders the loaded system information', (tester) async {
    final cubit = SystemInfoCubit(
      service: FakeSystemInfoService(GetSystemInfoSuccess(buildSystemInfo())),
    );

    await tester.pumpWidget(wrap(SystemInfoPanel(cubit: cubit)));
    await tester.pumpAndSettle();

    expect(find.text('Sistema operativo'), findsOneWidget);
    expect(find.text('Raspbian GNU/Linux 12'), findsOneWidget);
    expect(find.text('Kernel'), findsOneWidget);
    expect(find.text('6.1.0-rpi'), findsOneWidget);
    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('Temperatura'), findsOneWidget);
    expect(find.text('Direcciones IP'), findsOneWidget);
  });

  testWidgets('renders an error with a retry action', (tester) async {
    final cubit = SystemInfoCubit(
      service: FakeSystemInfoService(const GetSystemInfoFailed(GenericError())),
    );

    await tester.pumpWidget(wrap(SystemInfoPanel(cubit: cubit)));
    await tester.pumpAndSettle();

    expect(find.text('unexpected_error'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
