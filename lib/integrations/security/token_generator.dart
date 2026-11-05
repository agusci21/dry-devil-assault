import 'dart:convert';
import 'dart:math';

import 'package:dry_devil/integrations/security/i_token_generator.dart';

/// [ITokenGenerator] backed by the platform CSPRNG.
///
/// Uses 32 random bytes encoded as base64Url without padding (43 characters),
/// which is safe to embed in HTTP headers and URLs.
final class TokenGenerator implements ITokenGenerator {
  const TokenGenerator();

  /// Number of random bytes mixed into every token.
  static const int tokenByteLength = 32;

  @override
  String generate() {
    final random = Random.secure();
    final bytes = List<int>.generate(
      tokenByteLength,
      (_) => random.nextInt(256),
      growable: false,
    );
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}
