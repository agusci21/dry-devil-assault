import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';

/// One entry of the DoS run history.
///
/// It deliberately stores no payload contents, credentials or local paths.
/// Persistence is not implemented yet: the UI phase keeps these records in
/// memory and a future backend can serialize [toJson] into a Hive box.
final class DosRunRecord extends Equatable {
  const DosRunRecord({
    required this.id,
    required this.startedAt,
    required this.techniqueId,
    required this.family,
    required this.target,
    required this.outcome,
    this.finishedAt,
    this.port,
    this.durationSeconds,
    this.rate,
    this.concurrency,
    this.interfaceName,
    this.bssid,
    this.spoofSource,
    this.exitCode,
    this.errorCode,
  });

  final String id;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String techniqueId;
  final DosFamily family;
  final String target;
  final int? port;
  final int? durationSeconds;
  final int? rate;
  final int? concurrency;
  final String? interfaceName;
  final String? bssid;
  final String? spoofSource;
  final int? exitCode;
  final DosOutcome outcome;
  final String? errorCode;

  Duration? get duration => finishedAt?.difference(startedAt);

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'startedAt': startedAt.toUtc().toIso8601String(),
      'finishedAt': finishedAt?.toUtc().toIso8601String(),
      'techniqueId': techniqueId,
      'family': family.name,
      'target': target,
      'port': port,
      'durationSeconds': durationSeconds,
      'rate': rate,
      'concurrency': concurrency,
      'interfaceName': interfaceName,
      'bssid': bssid,
      'spoofSource': spoofSource,
      'exitCode': exitCode,
      'outcome': outcome.name,
      'errorCode': errorCode,
    };
  }

  @override
  List<Object?> get props => [
    id,
    startedAt,
    finishedAt,
    techniqueId,
    family,
    target,
    port,
    durationSeconds,
    rate,
    concurrency,
    interfaceName,
    bssid,
    spoofSource,
    exitCode,
    outcome,
    errorCode,
  ];
}
