import 'dart:io';

import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';

/// Signature of the underlying process exit function. Kept injectable so tests
/// can substitute a spy instead of terminating the test process.
typedef ExitProcess = void Function(int code);

/// `IAppLifecycle` implementation that terminates the process via `exit(0)`.
final class AppLifecycle implements IAppLifecycle {
  AppLifecycle({ExitProcess? exitProcess}) : _exitProcess = exitProcess ?? exit;

  final ExitProcess _exitProcess;

  @override
  void close() => _exitProcess(0);
}
