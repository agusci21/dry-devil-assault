import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_runtime_snapshot.dart';

/// State of the OpenVAS section in Settings.
///
/// A single immutable snapshot drives the whole section: the runtime snapshot,
/// the discovered servers, the async flags, the last message/error and a
/// bounded install log.
final class OpenVasSettingsState extends Equatable {
  const OpenVasSettingsState({
    this.isLoading = false,
    this.isBusy = false,
    this.snapshot,
    this.servers = const <GvmServer>[],
    this.message,
    this.error,
    this.logLines = const <String>[],
  });

  const OpenVasSettingsState.initial() : this();

  /// Maximum number of install log lines kept in memory.
  static const int maxLogLines = 10;

  /// A snapshot is being read.
  final bool isLoading;

  /// An action (install/start/stop/discover/select) is in progress.
  final bool isBusy;

  /// Last successfully read runtime snapshot.
  final OpenVasRuntimeSnapshot? snapshot;

  /// Last discovery result.
  final List<GvmServer> servers;

  /// Success feedback for the operator (Spanish).
  final String? message;

  /// Normalized error message for the operator, if the last action failed.
  final String? error;

  /// Bounded installation log, oldest first.
  final List<String> logLines;

  OpenVasSettingsState copyWith({
    bool? isLoading,
    bool? isBusy,
    Object? snapshot = _unset,
    List<GvmServer>? servers,
    Object? message = _unset,
    Object? error = _unset,
    List<String>? logLines,
  }) {
    return OpenVasSettingsState(
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      snapshot: identical(snapshot, _unset)
          ? this.snapshot
          : snapshot as OpenVasRuntimeSnapshot?,
      servers: servers ?? this.servers,
      message: identical(message, _unset) ? this.message : message as String?,
      error: identical(error, _unset) ? this.error : error as String?,
      logLines: logLines ?? this.logLines,
    );
  }

  @override
  List<Object?> get props => [
    isLoading,
    isBusy,
    snapshot,
    servers,
    message,
    error,
    logLines,
  ];
}

const Object _unset = Object();
