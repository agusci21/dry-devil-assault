import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/find_all_handshake_captures_query.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/save_handshake_capture_command.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_output.dart';

/// `IHandshakeHistoryService` implementation.
final class HandshakeHistoryService implements IHandshakeHistoryService {
  HandshakeHistoryService({
    required IHandshakeHistoryRepository repository,
  }) : _repository = repository;

  final IHandshakeHistoryRepository _repository;

  @override
  Future<SaveHandshakeCaptureOutput> save(
    SaveHandshakeCaptureInput input,
  ) async {
    final result = await _repository.save(
      SaveHandshakeCaptureCommand(input.record),
    );
    return result.fold(
      onSuccess: (_) => const SaveHandshakeCaptureSuccess(),
      onFailure: SaveHandshakeCaptureFailed.new,
    );
  }

  @override
  Future<GetHandshakeHistoryOutput> load(GetHandshakeHistoryInput input) async {
    final result = await _repository.findAll(
      const FindAllHandshakeCapturesQuery(),
    );
    return result.fold(
      onSuccess: GetHandshakeHistorySuccess.new,
      onFailure: GetHandshakeHistoryFailed.new,
    );
  }
}
