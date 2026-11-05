// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/remote_ui/entities/ui_navigation.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';

/// A complete screen sent to the remote client.
final class UiScreen extends Equatable {
  const UiScreen({
    required this.id,
    required this.title,
    required this.revision,
    required this.root,
    this.nav = const [],
  });

  final String id;
  final String title;

  /// Monotonic patch-order counter, not a schema version.
  final int revision;

  /// Server-driven lateral menu. Empty when the server does not send one.
  final List<UiNavItem> nav;

  final UiNode root;

  Map<String, Object?> toJson() {
    final json = <String, Object?>{
      'id': id,
      'title': title,
      'revision': revision,
    };
    if (nav.isNotEmpty) {
      json['nav'] = [for (final item in nav) item.toJson()];
    }
    json['root'] = root.toJson();
    return json;
  }

  UiScreen copyWith({
    String? id,
    String? title,
    int? revision,
    UiNode? root,
    List<UiNavItem>? nav,
  }) {
    return UiScreen(
      id: id ?? this.id,
      title: title ?? this.title,
      revision: revision ?? this.revision,
      root: root ?? this.root,
      nav: nav ?? this.nav,
    );
  }

  UiScreen withRevision(int revision) => copyWith(revision: revision);

  @override
  List<Object?> get props => [id, title, revision, nav, root];
}
