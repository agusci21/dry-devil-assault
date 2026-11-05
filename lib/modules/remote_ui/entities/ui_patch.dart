// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';

/// Incremental update over the last full screen.
sealed class UiPatch {
  const UiPatch();

  Map<String, Object?> toJson();
}

/// Changes `props.<path>` of the node with [id].
final class UiSetPatch extends UiPatch {
  const UiSetPatch({required this.id, required this.path, required this.value});

  final String id;
  final String path;
  final Object? value;

  @override
  Map<String, Object?> toJson() => {
    'op': 'set',
    'id': id,
    'path': path,
    'value': value,
  };
}

/// Appends [value] to a list node (`console.lines`, `list.items`).
final class UiAppendPatch extends UiPatch {
  const UiAppendPatch({required this.id, required this.value, this.max});

  final String id;
  final Object? value;

  /// Maximum list length. The head is trimmed when exceeded.
  final int? max;

  @override
  Map<String, Object?> toJson() {
    final json = <String, Object?>{'op': 'append', 'id': id, 'value': value};
    if (max != null) json['max'] = max;
    return json;
  }
}

/// Replaces the whole node with [id].
final class UiReplacePatch extends UiPatch {
  const UiReplacePatch({required this.id, required this.node});

  final String id;
  final UiNode node;

  @override
  Map<String, Object?> toJson() => {
    'op': 'replace',
    'id': id,
    'node': node.toJson(),
  };
}
