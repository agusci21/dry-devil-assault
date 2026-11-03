import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';

/// State of the saved handshake history.
sealed class HandshakeHistoryState extends Equatable {
  const HandshakeHistoryState();

  @override
  List<Object?> get props => const [];
}

final class HandshakeHistoryInitial extends HandshakeHistoryState {
  const HandshakeHistoryInitial();
}

final class HandshakeHistoryLoading extends HandshakeHistoryState {
  const HandshakeHistoryLoading();
}

final class HandshakeHistoryLoaded extends HandshakeHistoryState {
  const HandshakeHistoryLoaded(this.records);

  final List<HandshakeRecord> records;

  @override
  List<Object?> get props => [records];
}

final class HandshakeHistoryFailed extends HandshakeHistoryState {
  const HandshakeHistoryFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
