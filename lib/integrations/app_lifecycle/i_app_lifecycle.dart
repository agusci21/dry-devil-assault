/// Terminates the running application.
///
/// On the kiosk target (Linux desktop, fullscreen) this ends the GTK process.
/// It lives behind an abstraction so the UI can request an exit without
/// reaching for `dart:io` directly, and so tests can substitute a spy instead
/// of terminating the test process.
abstract class IAppLifecycle {
  /// Flushes pending audit logs before terminating the process.
  Future<void> close();
}
