import 'package:dry_devil/integrations/app_lifecycle/app_lifecycle.dart';
import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';
import 'package:dry_devil/integrations/injector/i_injector.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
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

/// Composition root. Registers every dependency in the service locator.
abstract final class IoCManager {
  static IInjector? _injector;

  static void registerDependencies({IInjector? injector}) {
    _injector = injector ?? Injector();
    final i = _injector!;

    i
      ..registerLazySingleton<IAppLifecycle>(AppLifecycle.new)
      ..registerLazySingleton<IProcessRunner>(ProcessRunner.new)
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
