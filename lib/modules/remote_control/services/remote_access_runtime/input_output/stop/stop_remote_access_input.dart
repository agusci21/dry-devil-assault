import 'package:equatable/equatable.dart';

/// Input for stopping the remote control API listener.
///
/// Stopping does not alter the persisted configuration.
final class StopRemoteAccessInput extends Equatable {
  const StopRemoteAccessInput();

  @override
  List<Object?> get props => const [];
}
