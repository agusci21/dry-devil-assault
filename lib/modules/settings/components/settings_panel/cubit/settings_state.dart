import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';

/// State of the settings panel.
///
/// One immutable snapshot drives the whole screen: the persisted settings,
/// the current directory picker position, the asynchronous flags and the last
/// normalized error.
final class SettingsState extends Equatable {
  const SettingsState({
    this.settings = AppSettings.defaults,
    this.browsePath = AppConstants.defaultLogDirectory,
    this.directories = const <DirectoryEntry>[],
    this.isLoading = true,
    this.isBrowsing = false,
    this.isSaving = false,
    this.saved = false,
    this.writable = false,
    this.error,
  });

  final AppSettings settings;

  /// Directory currently listed by the touch picker.
  final String browsePath;

  final List<DirectoryEntry> directories;

  final bool isLoading;

  final bool isBrowsing;

  final bool isSaving;

  /// Whether the last save completed successfully; cleared by any edit.
  final bool saved;

  /// Whether [browsePath] accepts a new file.
  final bool writable;

  final AppError? error;

  /// Log directory in effect: the configured one or the platform default.
  String get configuredLogDirectory =>
      settings.logDirectory ?? AppConstants.defaultLogDirectory;

  SettingsState copyWith({
    AppSettings? settings,
    String? browsePath,
    List<DirectoryEntry>? directories,
    bool? isLoading,
    bool? isBrowsing,
    bool? isSaving,
    bool? saved,
    bool? writable,
    AppError? error,
    bool clearError = false,
  }) {
    return SettingsState(
      settings: settings ?? this.settings,
      browsePath: browsePath ?? this.browsePath,
      directories: directories ?? this.directories,
      isLoading: isLoading ?? this.isLoading,
      isBrowsing: isBrowsing ?? this.isBrowsing,
      isSaving: isSaving ?? this.isSaving,
      saved: saved ?? this.saved,
      writable: writable ?? this.writable,
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [
    settings,
    browsePath,
    Object.hashAll(directories),
    isLoading,
    isBrowsing,
    isSaving,
    saved,
    writable,
    error,
  ];
}
