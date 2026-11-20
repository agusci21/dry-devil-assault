import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';

/// Top-level sections of the settings panel.
///
/// The section title and subtitle feed the shell appbar, so adding a module
/// only needs a new enum value.
enum SettingsSection {
  general(headerTitle: 'General', headerSubtitle: 'Ajustes'),
  trustedDevices(
    headerTitle: 'Confianza',
    headerSubtitle: 'Dispositivos de confianza',
  ),
  bettercap(
    headerTitle: 'Bettercap',
    headerSubtitle: 'Descubrimiento de hosts',
  ),
  openvas(
    headerTitle: 'OpenVAS',
    headerSubtitle: 'Servidor de vulnerabilidades',
  ),
  remoteControl(
    headerTitle: 'Control remoto',
    headerSubtitle: 'Terminal por Bluetooth',
  ),
  usbPort(headerTitle: 'Puerto único USB', headerSubtitle: 'Gadget o host');

  const SettingsSection({
    required this.headerTitle,
    required this.headerSubtitle,
  });

  final String headerTitle;
  final String headerSubtitle;
}

/// State of the settings panel.
///
/// One immutable snapshot drives the whole screen: the persisted settings,
/// the current directory picker position, the asynchronous flags and the last
/// normalized error.
final class SettingsState extends Equatable {
  const SettingsState({
    this.settings = AppSettings.defaults,
    this.section = SettingsSection.general,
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

  /// Active top-level tab.
  final SettingsSection section;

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
    SettingsSection? section,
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
      section: section ?? this.section,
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
    section,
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
