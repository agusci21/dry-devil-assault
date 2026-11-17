// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

/// Outcome of restoring an interface to managed mode.
///
/// Restoration is best-effort: [failures] lists the commands that did not
/// complete while the rest of the sequence still ran. When nothing failed,
/// [isComplete] is `true`.
final class MonitorRestoreResult extends Equatable {
  const MonitorRestoreResult({
    required this.baseInterface,
    this.monitorInterface,
    required this.restored,
    this.failures = const <String>[],
  });

  final String baseInterface;

  /// Monitor interface that was torn down, when known.
  final String? monitorInterface;

  /// `false` when the lease was not owned by this manager and nothing ran.
  final bool restored;

  final List<String> failures;

  bool get isComplete => failures.isEmpty;

  @override
  List<Object?> get props => [
    baseInterface,
    monitorInterface,
    restored,
    failures,
  ];
}
