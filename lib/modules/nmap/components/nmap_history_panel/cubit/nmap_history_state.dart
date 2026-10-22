import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';

/// State of the saved-scan history.
sealed class NmapHistoryState extends Equatable {
  const NmapHistoryState();

  @override
  List<Object?> get props => const [];
}

final class NmapHistoryInitial extends NmapHistoryState {
  const NmapHistoryInitial();
}

final class NmapHistoryLoading extends NmapHistoryState {
  const NmapHistoryLoading();
}

final class NmapHistoryLoaded extends NmapHistoryState {
  const NmapHistoryLoaded(this.records);

  final List<NmapScanRecord> records;

  @override
  List<Object?> get props => [records];
}

final class NmapHistoryFailed extends NmapHistoryState {
  const NmapHistoryFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
