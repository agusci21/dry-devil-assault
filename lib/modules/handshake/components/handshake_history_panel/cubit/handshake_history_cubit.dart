import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_state.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';

/// Loads saved handshake captures for the history panel.
final class HandshakeHistoryCubit
    extends Cubit<HandshakeHistoryState> {
  HandshakeHistoryCubit({required IHandshakeHistoryService service})
    : _service = service,
      super(const HandshakeHistoryInitial());

  final IHandshakeHistoryService _service;

  Future<void> load() async {
    if (state is HandshakeHistoryLoading) return;
    emit(const HandshakeHistoryLoading());
    final output = await _service.load(const GetHandshakeHistoryInput());
    if (isClosed) return;
    switch (output) {
      case GetHandshakeHistorySuccess(:final records):
        emit(HandshakeHistoryLoaded(records));
      case GetHandshakeHistoryFailed(:final error):
        emit(HandshakeHistoryFailed(error));
    }
  }
}
