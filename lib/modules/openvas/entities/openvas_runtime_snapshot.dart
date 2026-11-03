import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/openvas/entities/docker_compose_status.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_requirements.dart';

/// Immutable snapshot of the local OpenVAS runtime for the settings section.
///
/// Every field is optional or safe-defaulted: the runtime service never throws,
/// so the UI can always render a consistent state.
final class OpenVasRuntimeSnapshot extends Equatable {
  const OpenVasRuntimeSnapshot({
    required this.compose,
    required this.requirements,
    this.endpoint,
    this.health,
    this.publishedUrl,
  });

  /// Docker/Compose availability and project state.
  final DockerComposeStatus compose;

  /// Environment requirements probed on the device.
  final OpenVasRequirements requirements;

  /// Endpoint persisted by the operator, if any.
  final OpenVasEndpoint? endpoint;

  /// Health reported by the selected bridge, only when the project is running.
  final GvmHealth? health;

  /// URL published by the bridge (`http://<lan-ip>:9391`), if resolvable.
  final String? publishedUrl;

  /// The compose project has at least one running service.
  bool get isRunning => compose.running;

  /// The compose project was extracted into the app support directory.
  bool get isInstalled => compose.projectPresent;

  /// The NVT feeds finished synchronizing.
  bool get isReady => health?.feedsReady ?? false;

  /// The bridge answered and gvmd is reachable.
  bool get isReachable => health?.gvmd == 'ok';

  @override
  List<Object?> get props => [
    compose,
    requirements,
    endpoint,
    health,
    publishedUrl,
  ];
}
