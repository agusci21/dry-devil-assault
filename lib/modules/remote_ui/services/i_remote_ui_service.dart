// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';

/// One protocol reply produced by a UI operation.
final class UiReply {
  const UiReply({required this.type, required this.payload});

  /// `ui.screen` or `ui.patch`.
  final String type;

  /// Flat payload of the control envelope.
  final Map<String, Object?> payload;
}

/// Result of opening a screen or reducing an event.
final class UiOutcome {
  const UiOutcome({this.replies = const [], this.error});

  final List<UiReply> replies;
  final AppError? error;
}

/// Asynchronous message published to the connection that owns the UI.
final class UiOutbound {
  const UiOutbound({
    required this.sessionId,
    required this.id,
    required this.type,
    required this.payload,
  });

  final String sessionId;

  /// Correlation id of the request that started the asynchronous work.
  final String id;

  /// `ui.screen` or `ui.patch`.
  final String type;

  /// Flat payload of the control envelope.
  final Map<String, Object?> payload;
}

/// Authoritative server-driven UI session.
abstract interface class IRemoteUiService {
  /// Asynchronous screens and patches produced while a reducer runs.
  Stream<UiOutbound> get events;

  /// Screens advertised in the `hello` message.
  List<Map<String, Object?>> get screenCatalog;

  /// Opens (or resumes) a screen and returns the full screen.
  Future<UiOutcome> open({required String sessionId, required String screen});

  /// Reduces one interaction.
  Future<UiOutcome> event({
    required String sessionId,
    required String screen,
    required UiEvent event,
    required int? revision,
    required String requestId,
  });

  /// Releases UI ownership for [sessionId] without cancelling running work.
  void close(String sessionId);
}
