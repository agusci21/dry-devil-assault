import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/entities/field_service_status.dart';

/// State of the field-control section.
///
/// A single immutable snapshot drives the whole section: the last known status
/// of every script, the async flags, the last error and whether the prepare
/// action already succeeded.
final class FieldControlState extends Equatable {
  const FieldControlState({
    this.statuses = const <FieldServiceStatus>[],
    this.isLoading = false,
    this.isBusy = false,
    this.error,
    this.prepared = false,
  });

  /// Last successfully read status of each field service.
  final List<FieldServiceStatus> statuses;

  /// A status read is in progress.
  final bool isLoading;

  /// A toggle/prepare/power request is in progress.
  final bool isBusy;

  /// Normalized error of the last failed operation, if any.
  final AppError? error;

  /// `true` after the prepare action succeeded.
  final bool prepared;

  /// Status of [service], or `null` when it has not been read yet.
  FieldServiceStatus? statusOf(FieldService service) {
    for (final status in statuses) {
      if (status.service == service) return status;
    }
    return null;
  }

  /// The device is ready for field work.
  ///
  /// Either the prepare action already succeeded or the three core services
  /// (Bluetooth, terminal and remote control) report themselves as active.
  bool get isPrepared {
    if (prepared) return true;
    return (statusOf(FieldService.bluetooth)?.active ?? false) &&
        (statusOf(FieldService.terminal)?.active ?? false) &&
        (statusOf(FieldService.control)?.active ?? false);
  }

  /// At least one field script is installed.
  bool get isAnyInstalled => statuses.any((status) => status.installed);

  FieldControlState copyWith({
    Object? statuses = _unset,
    bool? isLoading,
    bool? isBusy,
    Object? error = _unset,
    bool? prepared,
  }) {
    return FieldControlState(
      statuses: identical(statuses, _unset)
          ? this.statuses
          : statuses as List<FieldServiceStatus>,
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      error: identical(error, _unset) ? this.error : error as AppError?,
      prepared: prepared ?? this.prepared,
    );
  }

  @override
  List<Object?> get props => [statuses, isLoading, isBusy, error, prepared];
}

const Object _unset = Object();
