import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/security/token_generator.dart';

void main() {
  group('TokenGenerator', () {
    const generator = TokenGenerator();

    test('returns 43 unpadded base64Url characters', () {
      final token = generator.generate();

      expect(token.length, 43);
      expect(token, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
      expect(token, isNot(contains('=')));
      expect(TokenGenerator.tokenByteLength, 32);
    });

    test('produces a different token on every call', () {
      final first = generator.generate();
      final second = generator.generate();

      expect(first, isNot(second));
    });
  });
}
