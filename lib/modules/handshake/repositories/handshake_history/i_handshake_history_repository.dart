import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/find_all_handshake_captures_query.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/save_handshake_capture_command.dart';

/// Persistence contract for handshake capture history.
abstract interface class IHandshakeHistoryRepository {
  Future<Result<bool>> save(SaveHandshakeCaptureCommand command);

  Future<Result<List<HandshakeRecord>>> findAll(
    FindAllHandshakeCapturesQuery query,
  );
}
