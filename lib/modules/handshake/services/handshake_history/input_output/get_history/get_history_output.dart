import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';

sealed class GetHandshakeHistoryOutput {
  const GetHandshakeHistoryOutput();
}

final class GetHandshakeHistorySuccess extends GetHandshakeHistoryOutput {
  const GetHandshakeHistorySuccess(this.records);

  final List<HandshakeRecord> records;
}

final class GetHandshakeHistoryFailed extends GetHandshakeHistoryOutput {
  const GetHandshakeHistoryFailed(this.error);

  final AppError error;
}
