import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/entities/bt_shell_status.dart';

/// State of the remote-control section.
///
/// A single immutable snapshot drives the whole section: the last known
/// Bluetooth shell status, the async flags and the last message/error.
final class RemoteControlState extends Equatable {
  const RemoteControlState({
    this.status,
    this.isLoading = false,
    this.isBusy = false,
    this.error,
    this.message,
  });

  /// Last successfully read unit status, or `null` before the first read.
  final BtShellStatus? status;

  /// A status read is in progress.
  final bool isLoading;

  /// An enable/disable request is in progress.
  final bool isBusy;

  /// Normalized error of the last failed operation, if any.
  final AppError? error;

  /// Success feedback for the operator (Spanish), if any.
  final String? message;

  /// The unit file is installed and can be managed.
  bool get isAvailable => status?.isInstalled ?? false;

  /// The Bluetooth shell is accepting connections.
  bool get isOn => status?.isRunning ?? false;

  RemoteControlState copyWith({
    Object? status = _unset,
    bool? isLoading,
    bool? isBusy,
    Object? error = _unset,
    Object? message = _unset,
  }) {
    return RemoteControlState(
      status: identical(status, _unset)
          ? this.status
          : status as BtShellStatus?,
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      error: identical(error, _unset) ? this.error : error as AppError?,
      message: identical(message, _unset) ? this.message : message as String?,
    );
  }

  @override
  List<Object?> get props => [status, isLoading, isBusy, error, message];
}

const Object _unset = Object();
