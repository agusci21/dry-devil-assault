import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_state.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

/// Coordinates reading the host system snapshot and exposing it as UI state.
final class SystemInfoCubit extends Cubit<SystemInfoState> {
  SystemInfoCubit({required ISystemInfoService service})
    : _service = service,
      super(const SystemInfoInitial());

  final ISystemInfoService _service;

  Future<void> load() async {
    emit(const SystemInfoLoading());
    final output = await _service.getSystemInfo(const GetSystemInfoInput());
    switch (output) {
      case GetSystemInfoSuccess(:final info):
        emit(SystemInfoLoaded(info));
      case GetSystemInfoFailed(:final error):
        emit(SystemInfoFailed(error));
    }
  }
}
