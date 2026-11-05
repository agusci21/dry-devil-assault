import 'package:equatable/equatable.dart';

/// Input for [IRemoteAccessService.regenerateToken]. No parameters — the new
/// token is produced by the injected generator.
final class RegenerateTokenInput extends Equatable {
  const RegenerateTokenInput();

  @override
  List<Object?> get props => const [];
}
