import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_network.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';

/// Immutable snapshot of the WiFi client panel.
final class WifiClientState extends Equatable {
  const WifiClientState({
    this.networks = const <WifiNetwork>[],
    this.status,
    this.isLoading = false,
    this.isBusy = false,
    this.error,
  });

  /// Networks of the last successful scan.
  final List<WifiNetwork> networks;

  /// Last runtime status, or `null` before the first successful read.
  final WifiStatus? status;

  /// A scan/status read is in progress.
  final bool isLoading;

  /// A mutation (connect/disconnect/forget) is in progress.
  final bool isBusy;

  /// Normalized error of the last failed operation, if any.
  final AppError? error;

  WifiClientState copyWith({
    List<WifiNetwork>? networks,
    Object? status = _unset,
    bool? isLoading,
    bool? isBusy,
    Object? error = _unset,
  }) {
    return WifiClientState(
      networks: networks ?? this.networks,
      status: identical(status, _unset) ? this.status : status as WifiStatus?,
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      error: identical(error, _unset) ? this.error : error as AppError?,
    );
  }

  @override
  List<Object?> get props => [networks, status, isLoading, isBusy, error];
}

const Object _unset = Object();
