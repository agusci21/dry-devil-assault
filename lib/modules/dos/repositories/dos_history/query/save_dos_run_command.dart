import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';

/// Command to persist one finished DoS run.
final class SaveDosRunCommand {
  const SaveDosRunCommand(this.record);

  final DosRunRecord record;
}
