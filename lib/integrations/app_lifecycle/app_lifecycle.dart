import 'dart:io';

import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';

/// Signature of the underlying process exit function. Kept injectable so tests
/// can substitute a spy instead of terminating the test process.
typedef ExitProcess = void Function(int code);

/// `IAppLifecycle` implementation that terminates the process via `exit(0)`.
///
/// The explicit log/flush before exiting is intentional: `exit()` drops
/// buffered I/O, and the last lines are often the most valuable when auditing a
/// failure over SSH.
final class AppLifecycle implements IAppLifecycle {
  AppLifecycle({
    ExitProcess? exitProcess,
    IAppLogger? logger,
  }) : _exitProcess = exitProcess ?? exit,
       _logger = logger ?? const NoopAppLogger();

  final ExitProcess _exitProcess;
  final IAppLogger _logger;

  @override
  Future<void> close() async {
    _logger.info(
      'app.stop',
      'Cierre solicitado por el operador.',
    );
    await _logger.flush();
    _exitProcess(0);
  }
}
