import 'package:equatable/equatable.dart';

/// Input for [IRemoteAccessService.read]. No parameters — the configuration is
/// a singleton document.
final class ReadRemoteAccessInput extends Equatable {
  const ReadRemoteAccessInput();

  @override
  List<Object?> get props => const [];
}
