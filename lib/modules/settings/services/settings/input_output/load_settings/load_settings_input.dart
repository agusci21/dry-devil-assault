import 'package:equatable/equatable.dart';

/// Input for [ISettingsService.load]. No parameters — settings are a
/// singleton document.
final class LoadSettingsInput extends Equatable {
  const LoadSettingsInput();

  @override
  List<Object?> get props => const [];
}
