// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:equatable/equatable.dart';

/// Declarative action attached to an interactive node.
///
/// Every interaction is an event: the renderer forwards it to the server and
/// the screen reducer decides what happens. The `navigate` type is resolved by
/// the remote UI service (`ui.navigate`), never by the screen reducer.
final class UiAction extends Equatable {
  const UiAction({required this.type, this.event = '', this.target});

  /// Navigation action: asks the client to send `ui.navigate` for [target].
  const UiAction.navigate(String target)
    : type = 'navigate',
      event = '',
      target = target;

  final String type;
  final String event;

  /// Destination screen id for `navigate` actions.
  final String? target;

  Map<String, Object?> toJson() {
    final json = <String, Object?>{'type': type};
    if (event.isNotEmpty) json['event'] = event;
    if (target != null) json['target'] = target;
    return json;
  }

  @override
  List<Object?> get props => [type, event, target];
}

/// One node of the server-driven screen tree.
final class UiNode {
  const UiNode({
    this.id,
    required this.type,
    this.props = const {},
    this.children = const [],
    this.action,
  });

  /// Stable identifier. Required on interactive nodes and on nodes that
  /// receive patches.
  final String? id;

  /// Node kind (`screen`, `header`, `field`, `button`, …).
  final String type;

  /// Free-form properties interpreted by each node type.
  final Map<String, Object?> props;

  final List<UiNode> children;
  final UiAction? action;

  UiNode copyWith({
    String? id,
    String? type,
    Map<String, Object?>? props,
    List<UiNode>? children,
    UiAction? action,
  }) {
    return UiNode(
      id: id ?? this.id,
      type: type ?? this.type,
      props: props ?? this.props,
      children: children ?? this.children,
      action: action ?? this.action,
    );
  }

  /// Serializes the node, omitting empty optional keys.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{};
    if (id != null && id!.isNotEmpty) json['id'] = id;
    json['type'] = type;
    if (props.isNotEmpty) json['props'] = props;
    if (action != null) json['action'] = action!.toJson();
    if (children.isNotEmpty) {
      json['children'] = [for (final child in children) child.toJson()];
    }
    return json;
  }
}
