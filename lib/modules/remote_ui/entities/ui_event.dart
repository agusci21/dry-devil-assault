// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:equatable/equatable.dart';

/// Interaction sent by the remote client.
final class UiEvent extends Equatable {
  const UiEvent({this.node, required this.event, this.value});

  /// Node that originated the event. `null` for screen-level events.
  final String? node;

  /// Semantic event name (`press`, `change`, …). The screen reducer interprets
  /// the meaning of the node identifier.
  final String event;

  final Object? value;

  @override
  List<Object?> get props => [node, event, value];
}
