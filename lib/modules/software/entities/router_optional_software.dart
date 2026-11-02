import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/entities/router_audit_tool.dart';

/// Optional Router Audit tool shown in the "Software opcional" section.
final class RouterOptionalSoftware extends Equatable {
  const RouterOptionalSoftware({required this.tool, required this.installed});

  final RouterAuditTool tool;
  final bool installed;

  bool get integrated => tool.integrated;
  String get installHint => tool.installHint;

  @override
  List<Object?> get props => [tool, installed];
}
