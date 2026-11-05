// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_patch.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';

/// Outcome of reducing one event against a screen state.
final class UiReduceResult {
  const UiReduceResult({
    required this.state,
    this.screen,
    this.patches = const [],
    this.error,
  });

  final Object state;

  /// Full screen replacement. `null` when the response is incremental.
  final UiScreen? screen;

  /// Synchronous patches returned to the caller of the event.
  final List<UiPatch> patches;

  final AppError? error;
}

/// Emits live patches produced asynchronously (for example Nmap console lines).
typedef UiPatchSink = void Function(List<UiPatch>);

/// Emits a full screen produced asynchronously.
typedef UiScreenSink = void Function(UiScreen);

/// Per-request context handed to a screen reducer.
final class UiScreenContext {
  const UiScreenContext({required this.emitPatches, required this.emitScreen});

  final UiPatchSink emitPatches;
  final UiScreenSink emitScreen;
}

/// Contract implemented by every server-driven screen.
abstract interface class IUiScreenDefinition {
  String get id;
  String get title;

  /// Creates the mutable state owned by the remote UI service.
  Object createState();

  /// Prepares the state before it is first built. Screens without setup work
  /// implement it as a no-op.
  Future<void> initialize(Object state);

  /// Builds a complete screen from the current state.
  UiScreen build(Object state);

  /// Whether the state has work in progress that must survive the session
  /// lease (for example a running Nmap scan).
  bool isBusy(Object state);

  /// Applies an event and returns the updated state plus the response.
  Future<UiReduceResult> reduce(
    Object state,
    UiEvent event,
    UiScreenContext context,
  );
}
