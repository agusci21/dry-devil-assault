import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';

/// Entrada de [IHashcatService.controlJob].
final class ControlHashcatJobInput {
  const ControlHashcatJobInput({
    required this.jobId,
    required this.action,
  });

  final String jobId;
  final HashcatJobControlAction action;
}
