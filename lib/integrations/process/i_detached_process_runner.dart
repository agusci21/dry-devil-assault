import 'package:dry_devil/integrations/process/i_process_runner.dart';

/// Optional capability: start a process in its own session/process group.
///
/// Long-running audit tools may spawn helpers of their own (siege workers,
/// slowhttptest threads). Signalling only the parent leaves those helpers
/// orphaned; when the runner starts the executable in a new session, the
/// reported pid is also the process-group id, so signals can target the whole
/// tree with `killPid(-pid, signal)`.
///
/// It is intentionally **not** part of [IProcessRunner] so existing fakes that
/// only implement the base contract keep compiling. Repositories feature-test
/// the injected runner instead of assuming the capability.
abstract interface class IDetachedProcessRunner {
  /// Starts [executable] detached from the app's process group.
  ///
  /// Implementations fall back to a regular start when the host cannot create a
  /// new session, so callers always get a usable [IProcessHandle].
  Future<IProcessHandle> startDetached(
    String executable,
    List<String> arguments,
  );
}
