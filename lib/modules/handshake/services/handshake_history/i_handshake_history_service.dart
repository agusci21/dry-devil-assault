import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_output.dart';

/// Service contract for saved handshake captures.
abstract interface class IHandshakeHistoryService {
  Future<SaveHandshakeCaptureOutput> save(SaveHandshakeCaptureInput input);

  Future<GetHandshakeHistoryOutput> load(GetHandshakeHistoryInput input);
}
