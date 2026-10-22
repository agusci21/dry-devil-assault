import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_state.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/i_nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';

/// Loads the scan history and exposes it to the history panel.
final class NmapHistoryCubit extends Cubit<NmapHistoryState> {
  NmapHistoryCubit({required INmapHistoryService service})
    : _service = service,
      super(const NmapHistoryInitial());

  final INmapHistoryService _service;

  Future<void> load() async {
    if (state is NmapHistoryLoading) return;
    emit(const NmapHistoryLoading());
    final output = await _service.load(const GetNmapHistoryInput());
    if (isClosed) return;
    switch (output) {
      case GetNmapHistorySuccess(:final records):
        emit(NmapHistoryLoaded(records));
      case GetNmapHistoryFailed(:final error):
        emit(NmapHistoryFailed(error));
    }
  }
}
