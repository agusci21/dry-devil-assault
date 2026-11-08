import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/entities/field_service_status.dart';

/// State of the device-services section.
///
/// A single immutable snapshot drives the whole section: the last known status
/// of every script, the async flags and the last error.
final class FieldControlState extends Equatable {
  const FieldControlState({
    this.statuses = const <FieldServiceStatus>[],
    this.isLoading = false,
    this.isBusy = false,
    this.error,
  });

  /// Last successfully read status of each device service.
  final List<FieldServiceStatus> statuses;

  /// A status read is in progress.
  final bool isLoading;

  /// A toggle/power request is in progress.
  final bool isBusy;

  /// Normalized error of the last failed operation, if any.
  final AppError? error;

  /// Status of [service], or `null` when it has not been read yet.
  FieldServiceStatus? statusOf(FieldService service) {
    for (final status in statuses) {
      if (status.service == service) return status;
    }
    return null;
  }

  /// At least one service script is installed.
  bool get isAnyInstalled => statuses.any((status) => status.installed);

  FieldControlState copyWith({
    Object? statuses = _unset,
    bool? isLoading,
    bool? isBusy,
    Object? error = _unset,
  }) {
    return FieldControlState(
      statuses: identical(statuses, _unset)
          ? this.statuses
          : statuses as List<FieldServiceStatus>,
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      error: identical(error, _unset) ? this.error : error as AppError?,
    );
  }

  @override
  List<Object?> get props => [statuses, isLoading, isBusy, error];
}

const Object _unset = Object();
