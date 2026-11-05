import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/security/hotspot_credentials_generator.dart';

void main() {
  group('HotspotCredentialsGenerator', () {
    test('generates a DryDevil SSID with six alphanumeric characters', () {
      final generator = HotspotCredentialsGenerator();

      for (var attempt = 0; attempt < 20; attempt++) {
        final ssid = generator.generateSsid();

        expect(ssid, startsWith(HotspotCredentialsGenerator.ssidPrefix));
        expect(
          ssid,
          hasLength(HotspotCredentialsGenerator.ssidPrefix.length + 6),
        );
        expect(
          ssid.substring(HotspotCredentialsGenerator.ssidPrefix.length),
          matches(RegExp(r'^[A-Za-z0-9]{6}$')),
        );
      }
    });

    test('generates a 32-character password with every class', () {
      final generator = HotspotCredentialsGenerator();
      final password = generator.generatePassword();

      expect(password, hasLength(HotspotCredentialsGenerator.passwordLength));
      expect(password, matches(RegExp(r'[A-Z]')));
      expect(password, matches(RegExp(r'[a-z]')));
      expect(password, matches(RegExp(r'[0-9]')));
      expect(password, matches(RegExp(r'[!@#%*+?\-_]')));
      expect(password, matches(RegExp(r'^[A-Za-z0-9!@#%*+?_\-]+$')));
      expect(password, isNot(contains(';')));
      expect(password, isNot(contains(',')));
      expect(password, isNot(contains(':')));
      expect(password, isNot(contains('"')));
      expect(password, isNot(contains('\\')));
    });

    test('does not repeat credentials across calls', () {
      final generator = HotspotCredentialsGenerator();

      expect(generator.generateSsid(), isNot(generator.generateSsid()));
      expect(generator.generatePassword(), isNot(generator.generatePassword()));
    });
  });
}
