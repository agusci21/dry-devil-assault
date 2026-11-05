import 'dart:io';

import 'package:dry_devil/core/result/result.dart';

/// Loads (or provisions) the TLS material used by the control listener.
///
/// The provider owns the filesystem and the `openssl` invocation; the HTTP
/// server only receives the ready [SecurityContext].
abstract interface class ITlsCertificateProvider {
  /// Returns a context backed by `cert.pem`/`key.pem` in [directory].
  ///
  /// When the pair is missing it is generated in place. Failures are
  /// normalized as `Failure(CouldNotExecute('tls_certificate_failed'))`.
  Future<Result<SecurityContext>> load({required String directory});
}
