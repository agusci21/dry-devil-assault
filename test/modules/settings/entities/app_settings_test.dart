import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';

void main() {
  group('AppSettings defaults', () {
    test('exposes the documented fallback values', () {
      expect(AppSettings.schemaVersion, 1);
      expect(AppSettings.defaultDebugHttpPort, 80);
      expect(AppSettings.defaults.logDirectory, isNull);
      expect(AppSettings.defaults.logLevel, AppLogLevel.info);
      expect(AppSettings.defaults.debugHttpEnabled, isFalse);
      expect(AppSettings.defaults.debugHttpPort, 80);
      expect(
        AppSettings.defaults.bettercapNmapAssistLevel,
        NmapAssistLevel.pingSweep,
      );
      expect(const AppSettings(), AppSettings.defaults);
    });
  });

  group('AppSettings.toMap', () {
    test('omits a null log directory', () {
      expect(const AppSettings().toMap(), {
        'schemaVersion': 1,
        'logLevel': 'info',
        'debugHttpEnabled': false,
        'debugHttpPort': 80,
        'bettercapNmapAssistLevel': 1,
      });
    });

    test('includes the configured log directory', () {
      const settings = AppSettings(
        logDirectory: '/var/log/dry_devil',
        logLevel: AppLogLevel.debug,
        debugHttpEnabled: true,
        debugHttpPort: 8080,
        bettercapNmapAssistLevel: NmapAssistLevel.deepNames,
      );

      expect(settings.toMap(), {
        'schemaVersion': 1,
        'logDirectory': '/var/log/dry_devil',
        'logLevel': 'debug',
        'debugHttpEnabled': true,
        'debugHttpPort': 8080,
        'bettercapNmapAssistLevel': 2,
      });
    });

    test('round-trips every Bettercap Nmap assist level', () {
      for (final level in NmapAssistLevel.values) {
        final settings = AppSettings(bettercapNmapAssistLevel: level);

        expect(
          AppSettings.fromMap(settings.toMap()).bettercapNmapAssistLevel,
          level,
        );
      }
    });
  });

  group('AppSettings.fromMap', () {
    test('parses a valid document and ignores schemaVersion', () {
      final settings = AppSettings.fromMap({
        'schemaVersion': 99,
        'logDirectory': '  /var/log/dry_devil  ',
        'logLevel': 'warn',
        'debugHttpEnabled': true,
        'debugHttpPort': 8080,
      });

      expect(settings.logDirectory, '/var/log/dry_devil');
      expect(settings.logLevel, AppLogLevel.warning);
      expect(settings.debugHttpEnabled, isTrue);
      expect(settings.debugHttpPort, 8080);
    });

    test('falls back to defaults for a non-map value', () {
      for (final raw in <Object?>[
        null,
        'settings',
        42,
        [1, 2],
      ]) {
        expect(AppSettings.fromMap(raw), AppSettings.defaults);
      }
    });

    test('ignores non-string keys and tolerates a raw map', () {
      final settings = AppSettings.fromMap(<Object?, Object?>{
        1: 'one',
        'logLevel': 'error',
        'debugHttpEnabled': true,
      });

      expect(settings.logLevel, AppLogLevel.error);
      expect(settings.debugHttpEnabled, isTrue);
    });

    test('normalizes empty and whitespace-only log directories to null', () {
      expect(AppSettings.fromMap({'logDirectory': ''}).logDirectory, isNull);
      expect(AppSettings.fromMap({'logDirectory': '   '}).logDirectory, isNull);
      expect(AppSettings.fromMap({'logDirectory': 7}).logDirectory, isNull);
    });

    test('maps unknown levels to info and warn to warning', () {
      expect(
        AppSettings.fromMap({'logLevel': 'unknown'}).logLevel,
        AppLogLevel.info,
      );
      expect(
        AppSettings.fromMap({'logLevel': 'warn'}).logLevel,
        AppLogLevel.warning,
      );
      expect(
        AppSettings.fromMap({'logLevel': 'DEBUG'}).logLevel,
        AppLogLevel.debug,
      );
      expect(AppSettings.fromMap({'logLevel': 3}).logLevel, AppLogLevel.info);
    });

    test('only enables debug HTTP for a literal true', () {
      expect(
        AppSettings.fromMap({'debugHttpEnabled': true}).debugHttpEnabled,
        isTrue,
      );
      expect(
        AppSettings.fromMap({'debugHttpEnabled': false}).debugHttpEnabled,
        isFalse,
      );
      expect(
        AppSettings.fromMap({'debugHttpEnabled': 'true'}).debugHttpEnabled,
        isFalse,
      );
      expect(
        AppSettings.fromMap({'debugHttpEnabled': 1}).debugHttpEnabled,
        isFalse,
      );
    });

    test('accepts only integer ports in the valid range', () {
      expect(AppSettings.fromMap({'debugHttpPort': 1}).debugHttpPort, 1);
      expect(
        AppSettings.fromMap({'debugHttpPort': 65535}).debugHttpPort,
        65535,
      );
      expect(AppSettings.fromMap({'debugHttpPort': 0}).debugHttpPort, 80);
      expect(AppSettings.fromMap({'debugHttpPort': 65536}).debugHttpPort, 80);
      expect(AppSettings.fromMap({'debugHttpPort': 1.5}).debugHttpPort, 80);
      expect(AppSettings.fromMap({'debugHttpPort': 1.0}).debugHttpPort, 80);
      expect(AppSettings.fromMap({'debugHttpPort': '8080'}).debugHttpPort, 80);
      expect(AppSettings.fromMap({'debugHttpPort': null}).debugHttpPort, 80);
      expect(AppSettings.fromMap(const {}).debugHttpPort, 80);
    });

    test('parses every Bettercap Nmap assist level from an int', () {
      expect(
        AppSettings.fromMap({'bettercapNmapAssistLevel': 0})
            .bettercapNmapAssistLevel,
        NmapAssistLevel.off,
      );
      expect(
        AppSettings.fromMap({'bettercapNmapAssistLevel': 1})
            .bettercapNmapAssistLevel,
        NmapAssistLevel.pingSweep,
      );
      expect(
        AppSettings.fromMap({'bettercapNmapAssistLevel': 2})
            .bettercapNmapAssistLevel,
        NmapAssistLevel.deepNames,
      );
    });

    test('falls back to the default for invalid Nmap assist levels', () {
      for (final raw in <Object?>['2', 3, -1, null]) {
        expect(
          AppSettings.fromMap({'bettercapNmapAssistLevel': raw})
              .bettercapNmapAssistLevel,
          NmapAssistLevel.defaultLevel,
        );
      }
    });

    test('builds an old document without the new key intact', () {
      final settings = AppSettings.fromMap({
        'schemaVersion': 1,
        'logDirectory': '/var/log',
        'logLevel': 'debug',
        'debugHttpEnabled': true,
        'debugHttpPort': 8080,
      });

      expect(settings.logDirectory, '/var/log');
      expect(settings.logLevel, AppLogLevel.debug);
      expect(settings.debugHttpEnabled, isTrue);
      expect(settings.debugHttpPort, 8080);
      expect(settings.bettercapNmapAssistLevel, NmapAssistLevel.pingSweep);
    });
  });

  group('AppSettings.copyWith', () {
    const original = AppSettings(
      logDirectory: '/old',
      logLevel: AppLogLevel.warning,
      debugHttpEnabled: true,
      debugHttpPort: 8080,
    );

    test('updates every provided field', () {
      final updated = original.copyWith(
        logDirectory: '/new',
        logLevel: AppLogLevel.debug,
        debugHttpEnabled: false,
        debugHttpPort: 9090,
      );

      expect(updated.logDirectory, '/new');
      expect(updated.logLevel, AppLogLevel.debug);
      expect(updated.debugHttpEnabled, isFalse);
      expect(updated.debugHttpPort, 9090);
    });

    test('updates only the Bettercap Nmap assist level', () {
      final updated = original.copyWith(
        bettercapNmapAssistLevel: NmapAssistLevel.off,
      );

      expect(updated.bettercapNmapAssistLevel, NmapAssistLevel.off);
      expect(updated.logDirectory, '/old');
      expect(updated.logLevel, AppLogLevel.warning);
      expect(updated.debugHttpEnabled, isTrue);
      expect(updated.debugHttpPort, 8080);
    });

    test('keeps the current values when no argument is provided', () {
      expect(original.copyWith(), original);
      expect(original.copyWith().logDirectory, '/old');
    });

    test('clears the log directory explicitly', () {
      final cleared = original.copyWith(clearLogDirectory: true);

      expect(cleared.logDirectory, isNull);
      expect(cleared.logLevel, AppLogLevel.warning);
      expect(cleared.debugHttpEnabled, isTrue);
      expect(cleared.debugHttpPort, 8080);
    });

    test('clearLogDirectory wins over a new directory', () {
      final cleared = original.copyWith(
        logDirectory: '/new',
        clearLogDirectory: true,
      );

      expect(cleared.logDirectory, isNull);
    });
  });

  group('AppSettings equality', () {
    const settings = AppSettings(
      logDirectory: '/logs',
      logLevel: AppLogLevel.error,
      debugHttpEnabled: true,
      debugHttpPort: 9090,
    );

    test('compares every property', () {
      const same = AppSettings(
        logDirectory: '/logs',
        logLevel: AppLogLevel.error,
        debugHttpEnabled: true,
        debugHttpPort: 9090,
      );

      expect(settings, same);
      expect(settings.hashCode, same.hashCode);
      expect(settings.props, [
        '/logs',
        AppLogLevel.error,
        true,
        9090,
        NmapAssistLevel.pingSweep,
      ]);
      expect(
        settings,
        isNot(
          const AppSettings(
            logDirectory: '/other',
            logLevel: AppLogLevel.error,
            debugHttpEnabled: true,
            debugHttpPort: 9090,
          ),
        ),
      );
      expect(
        settings,
        isNot(
          const AppSettings(
            logDirectory: '/logs',
            logLevel: AppLogLevel.info,
            debugHttpEnabled: true,
            debugHttpPort: 9090,
          ),
        ),
      );
      expect(
        settings,
        isNot(
          const AppSettings(
            logDirectory: '/logs',
            logLevel: AppLogLevel.error,
            debugHttpEnabled: false,
            debugHttpPort: 9090,
          ),
        ),
      );
      expect(
        settings,
        isNot(
          const AppSettings(
            logDirectory: '/logs',
            logLevel: AppLogLevel.error,
            debugHttpEnabled: true,
            debugHttpPort: 80,
          ),
        ),
      );
    });
  });
}
