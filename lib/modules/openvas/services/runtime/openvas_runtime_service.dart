import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/openvas/i_docker_compose_runtime.dart';
import 'package:dry_devil/integrations/openvas/i_gvm_bridge_client.dart';
import 'package:dry_devil/integrations/openvas/i_gvm_server_discovery.dart';
import 'package:dry_devil/integrations/openvas/i_openvas_endpoint_source.dart';
import 'package:dry_devil/integrations/openvas/i_openvas_requirements_probe.dart';
import 'package:dry_devil/modules/openvas/entities/docker_compose_status.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_requirements.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_runtime_snapshot.dart';
import 'package:dry_devil/modules/openvas/services/runtime/i_openvas_runtime_service.dart';

/// `IOpenVasRuntimeService` implementation.
///
/// Composes the OpenVAS integrations and keeps the snapshot tolerant: a failing
/// source never aborts the whole read, it only degrades its own field.
final class OpenVasRuntimeService implements IOpenVasRuntimeService {
  OpenVasRuntimeService({
    required IDockerComposeRuntime runtime,
    required IOpenVasRequirementsProbe probe,
    required IGvmBridgeClient bridgeClient,
    required IGvmServerDiscovery discovery,
    required IOpenVasEndpointSource endpointSource,
  }) : _runtime = runtime,
       _probe = probe,
       _bridgeClient = bridgeClient,
       _discovery = discovery,
       _endpointSource = endpointSource;

  final IDockerComposeRuntime _runtime;
  final IOpenVasRequirementsProbe _probe;
  final IGvmBridgeClient _bridgeClient;
  final IGvmServerDiscovery _discovery;
  final IOpenVasEndpointSource _endpointSource;

  /// Safe fallback used when the compose status cannot be read.
  static const DockerComposeStatus _missingCompose = DockerComposeStatus(
    dockerInstalled: false,
    composeInstalled: false,
    projectPresent: false,
    running: false,
    serviceCount: 0,
    runningCount: 0,
  );

  @override
  Future<OpenVasRuntimeSnapshot> snapshot() async {
    final requirements = await _probeRequirements();
    final compose = await _readComposeStatus();
    final endpoint = await _readEndpoint();

    GvmHealth? health;
    String? publishedUrl;
    if (compose.running) {
      final server = endpoint == null
          ? const GvmServer(host: OpenVasEndpoint.loopbackHost)
          : GvmServer(
              host: endpoint.host,
              port: endpoint.port,
              mode: endpoint.mode,
            );
      health = await _readHealth(server);
      publishedUrl = await _readPublishedUrl();
    }

    return OpenVasRuntimeSnapshot(
      compose: compose,
      requirements: requirements,
      endpoint: endpoint,
      health: health,
      publishedUrl: publishedUrl,
    );
  }

  @override
  Future<Result<void>> install({void Function(String line)? onLog}) async {
    final pulled = await _runtime.pull(onLog: onLog);
    if (pulled.isFailure) {
      return Failure<void>(pulled.errorOrNull!);
    }
    return _runtime.up(onLog: onLog);
  }

  @override
  Future<Result<void>> start({void Function(String line)? onLog}) {
    return _runtime.up(onLog: onLog);
  }

  @override
  Future<Result<void>> stop() => _runtime.stop();

  @override
  Future<Result<List<GvmServer>>> discover() => _discovery.discover();

  @override
  Future<Result<void>> selectEndpoint(OpenVasEndpoint? endpoint) {
    return _endpointSource.save(endpoint);
  }

  Future<OpenVasRequirements> _probeRequirements() async {
    try {
      return await _probe.probe();
    } catch (_) {
      return const OpenVasRequirements(items: []);
    }
  }

  Future<DockerComposeStatus> _readComposeStatus() async {
    try {
      return (await _runtime.status()).valueOrNull ?? _missingCompose;
    } catch (_) {
      return _missingCompose;
    }
  }

  Future<OpenVasEndpoint?> _readEndpoint() async {
    try {
      return (await _endpointSource.read()).valueOrNull;
    } catch (_) {
      return null;
    }
  }

  Future<GvmHealth?> _readHealth(GvmServer server) async {
    try {
      return (await _bridgeClient.health(server)).valueOrNull;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _readPublishedUrl() async {
    try {
      return (await _runtime.publishedUrl()).valueOrNull;
    } catch (_) {
      return null;
    }
  }
}
