import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_level.dart';

void main() {
  group('AppLogLevel', () {
    test('parses every name and the warn alias', () {
      expect(AppLogLevel.fromName('debug'), AppLogLevel.debug);
      expect(AppLogLevel.fromName('info'), AppLogLevel.info);
      expect(AppLogLevel.fromName('warning'), AppLogLevel.warning);
      expect(AppLogLevel.fromName('warn'), AppLogLevel.warning);
      expect(AppLogLevel.fromName('ERROR'), AppLogLevel.error);
      expect(AppLogLevel.fromName(' fatal '), AppLogLevel.fatal);
    });

    test('falls back for null, empty and unknown values', () {
      expect(AppLogLevel.fromName(null), AppLogLevel.info);
      expect(
        AppLogLevel.fromName(null, fallback: AppLogLevel.warning),
        AppLogLevel.warning,
      );
      expect(AppLogLevel.fromName(''), AppLogLevel.info);
      expect(AppLogLevel.fromName('verbose'), AppLogLevel.info);
      expect(
        AppLogLevel.fromName('verbose', fallback: AppLogLevel.error),
        AppLogLevel.error,
      );
    });

    test('allows the configured level and every level above it', () {
      expect(AppLogLevel.info.allows(AppLogLevel.debug), isFalse);
      expect(AppLogLevel.info.allows(AppLogLevel.info), isTrue);
      expect(AppLogLevel.info.allows(AppLogLevel.fatal), isTrue);
      expect(AppLogLevel.debug.allows(AppLogLevel.debug), isTrue);
    });
  });
}
