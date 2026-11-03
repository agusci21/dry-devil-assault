import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_runtime_snapshot.dart';

/// Domain facade over the local OpenVAS runtime and the selected bridge.
///
/// The integration layer (Docker Compose, requirements probe, bridge client,
/// discovery, endpoint storage) is composed here so the settings cubit only
/// depends on a single service. Operations return [Result] with normalized
/// errors and never throw.
abstract interface class IOpenVasRuntimeService {
  /// Reads requirements, compose state and the persisted endpoint.
  ///
  /// When the project is running it also queries bridge health and the
  /// published URL. Failing sources degrade to safe values instead of failing
  /// the whole snapshot.
  Future<OpenVasRuntimeSnapshot> snapshot();

  /// Pulls the compose images and then starts the project.
  ///
  /// Does not wait for the NVT feed synchronization.
  Future<Result<void>> install({void Function(String line)? onLog});

  /// Starts an already installed project.
  Future<Result<void>> start({void Function(String line)? onLog});

  /// Stops the project containers, preserving volumes.
  Future<Result<void>> stop();

  /// Discovers bridges reachable from this device.
  Future<Result<List<GvmServer>>> discover();

  /// Persists [endpoint], or clears the selection when it is `null`.
  Future<Result<void>> selectEndpoint(OpenVasEndpoint? endpoint);
}
