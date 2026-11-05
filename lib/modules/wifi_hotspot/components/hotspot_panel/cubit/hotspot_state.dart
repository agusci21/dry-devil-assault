import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';

/// Immutable snapshot of the own WiFi hotspot panel.
final class HotspotState extends Equatable {
  const HotspotState({
    this.status,
    this.isLoading = false,
    this.isBusy = false,
    this.saved = false,
    this.error,
  });

  /// Last runtime snapshot, or `null` before the first successful read.
  final HotspotStatus? status;

  /// A status read is in progress.
  final bool isLoading;

  /// A mutation (toggle/regenerate) is in progress.
  final bool isBusy;

  /// The last mutation was persisted successfully.
  final bool saved;

  /// Normalized error of the last failed operation, if any.
  final AppError? error;

  /// Whether the hotspot unit is currently running.
  bool get isRunning => status?.running ?? false;

  HotspotState copyWith({
    Object? status = _unset,
    bool? isLoading,
    bool? isBusy,
    bool? saved,
    Object? error = _unset,
    bool clearError = false,
  }) {
    return HotspotState(
      status: identical(status, _unset)
          ? this.status
          : status as HotspotStatus?,
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      saved: saved ?? this.saved,
      error: clearError
          ? null
          : identical(error, _unset)
          ? this.error
          : error as AppError?,
    );
  }

  @override
  List<Object?> get props => [status, isLoading, isBusy, saved, error];
}

const Object _unset = Object();
