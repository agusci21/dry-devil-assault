import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';

/// Command to persist one finished capture.
final class SaveHandshakeCaptureCommand {
  const SaveHandshakeCaptureCommand(this.record);

  final HandshakeRecord record;
}
