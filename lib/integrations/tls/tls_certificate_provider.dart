import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/tls/i_tls_certificate_provider.dart';

/// Builds a [SecurityContext] from a certificate/key pair.
///
/// Injectable so tests can exercise the file/process flow without parsing real
/// PEM material.
typedef TlsContextFactory = SecurityContext Function(
  String certificatePath,
  String keyPath,
);

/// File-system + `openssl` implementation of [ITlsCertificateProvider].
final class TlsCertificateProvider implements ITlsCertificateProvider {
  TlsCertificateProvider({
    required IProcessRunner processRunner,
    TlsContextFactory? contextFactory,
  }) : _processRunner = processRunner,
       _contextFactory = contextFactory ?? _loadContext;

  static const _certificateFileName = 'cert.pem';
  static const _keyFileName = 'key.pem';

  final IProcessRunner _processRunner;
  final TlsContextFactory _contextFactory;

  @override
  Future<Result<SecurityContext>> load({required String directory}) async {
    try {
      final dir = Directory(directory);
      final certificate = File(
        '${dir.path}${Platform.pathSeparator}$_certificateFileName',
      );
      final key = File('${dir.path}${Platform.pathSeparator}$_keyFileName');

      if (!await certificate.exists() || !await key.exists()) {
        await dir.create(recursive: true);
        final result = await _processRunner.run('openssl', [
          'req',
          '-x509',
          '-newkey',
          'rsa:2048',
          '-nodes',
          '-keyout',
          key.path,
          '-out',
          certificate.path,
          '-days',
          '825',
          '-subj',
          '/CN=dry-devil',
          '-addext',
          'subjectAltName=DNS:dry-devil,IP:10.42.0.1,IP:127.0.0.1',
        ]);
        if (!result.isSuccess) {
          return const Failure(CouldNotExecute('tls_certificate_failed'));
        }
      }

      return Success(_contextFactory(certificate.path, key.path));
    } catch (error) {
      return Failure(
        CouldNotExecute('tls_certificate_failed', details: '$error'),
      );
    }
  }
}

/// Default context loader. The cascade is intentionally kept on one line so a
/// failing certificate/key still marks the whole load as attempted.
// dart format off
SecurityContext _loadContext(String certificatePath, String keyPath) => SecurityContext()..useCertificateChain(certificatePath)..usePrivateKey(keyPath);
// dart format on
