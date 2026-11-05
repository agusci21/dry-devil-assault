import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_api_status.dart';

/// Immutable snapshot of the remote access section.
///
/// [config] is the editable projection; [status] is the last listener snapshot
/// (running/port/scheme) and [saved] tells whether the last mutation reached
/// the store.
final class RemoteAccessState extends Equatable {
  const RemoteAccessState({
    this.config = const RemoteAccessConfig(),
    this.host = defaultHost,
    this.status,
    this.isLoading = false,
    this.isBusy = false,
    this.saved = false,
    this.error,
  });

  /// Address advertised to the phone when the real one is not resolved yet.
  static const String defaultHost = '10.42.0.1';

  /// Configuration currently shown/edited by the operator.
  final RemoteAccessConfig config;

  /// Reachable IPv4 address of this host used by the URL and pairing QR.
  final String host;

  /// Last known listener status, or `null` before the first read.
  final RemoteApiStatus? status;

  /// A status read is in progress.
  final bool isLoading;

  /// An apply/regenerate request is in progress.
  final bool isBusy;

  /// The last mutation was persisted successfully.
  final bool saved;

  /// Normalized error of the last failed operation, if any.
  final AppError? error;

  /// Whether the listener is currently bound.
  bool get isRunning => status?.running ?? false;

  /// Real bound port, or `null` when stopped.
  int? get port => status?.port;

  /// Active scheme (`http`/`https`), or `null` when stopped.
  String? get scheme => status?.scheme;

  RemoteAccessState copyWith({
    RemoteAccessConfig? config,
    String? host,
    Object? status = _unset,
    bool? isLoading,
    bool? isBusy,
    bool? saved,
    Object? error = _unset,
    bool clearError = false,
  }) {
    return RemoteAccessState(
      config: config ?? this.config,
      host: host ?? this.host,
      status: identical(status, _unset)
          ? this.status
          : status as RemoteApiStatus?,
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
  List<Object?> get props => [
    config,
    host,
    status,
    isLoading,
    isBusy,
    saved,
    error,
  ];
}

const Object _unset = Object();
