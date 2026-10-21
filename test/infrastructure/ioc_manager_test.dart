import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/app_lifecycle/app_lifecycle.dart';
import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/process/process_runner.dart';
import 'package:dry_devil/integrations/system_info_source/i_system_info_source.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_source.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/repositories/system_info/i_system_info_repository.dart';
import 'package:dry_devil/modules/home/repositories/system_info/system_info_repository.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/system_info_service.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';

void main() {
  test('get throws when no dependencies are registered', () {
    IoCManager.reset();
    expect(() => IoCManager.get<AppShellCubit>(), throwsStateError);
  });

  test('registerDependencies resolves every dependency', () {
    IoCManager.registerDependencies();

    expect(IoCManager.get<IAppLifecycle>(), isA<AppLifecycle>());
    expect(IoCManager.get<IProcessRunner>(), isA<ProcessRunner>());
    expect(IoCManager.get<ISystemInfoSource>(), isA<SystemInfoSource>());
    expect(
      IoCManager.get<ISystemInfoRepository>(),
      isA<SystemInfoRepository>(),
    );
    expect(IoCManager.get<ISystemInfoService>(), isA<SystemInfoService>());
    expect(IoCManager.get<SystemInfoCubit>(), isA<SystemInfoCubit>());
    expect(IoCManager.get<AppShellCubit>(), isA<AppShellCubit>());
  });
}
