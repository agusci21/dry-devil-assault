import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';

void main() {
  group('AppSettings defaults', () {
    test('exposes the documented fallback values', () {
      expect(AppSettings.schemaVersion, 1);
      expect(AppSettings.defaultDebugHttpPort, 80);
      expect(AppSettings.defaultRemoteHttpPort, 8766);
      expect(AppSettings.defaultRemoteHttpsPort, 8767);
      expect(AppSettings.defaults.logDirectory, isNull);
      expect(AppSettings.defaults.logLevel, AppLogLevel.info);
      expect(AppSettings.defaults.debugHttpEnabled, isFalse);
      expect(AppSettings.defaults.debugHttpPort, 80);
      expect(AppSettings.defaults.remoteApiEnabled, isFalse);
      expect(AppSettings.defaults.remoteHttpsEnabled, isFalse);
      expect(AppSettings.defaults.remoteAuthEnabled, isTrue);
      expect(AppSettings.defaults.remoteApiToken, '');
      expect(AppSettings.defaults.remoteHttpPort, 8766);
      expect(AppSettings.defaults.remoteHttpsPort, 8767);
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
        'remoteApiEnabled': false,
        'remoteHttpsEnabled': false,
        'remoteAuthEnabled': true,
        'remoteApiToken': '',
        'remoteHttpPort': 8766,
        'remoteHttpsPort': 8767,
        'bettercapNmapAssistLevel': 1,
      });
    });

    test('includes the configured log directory', () {
      const settings = AppSettings(
        logDirectory: '/var/log/dry_devil',
        logLevel: AppLogLevel.debug,
        debugHttpEnabled: true,
        debugHttpPort: 8080,
        remoteApiEnabled: true,
        remoteHttpsEnabled: true,
        remoteAuthEnabled: false,
        remoteApiToken: 'abc123',
        remoteHttpPort: 9000,
        remoteHttpsPort: 9001,
        bettercapNmapAssistLevel: NmapAssistLevel.deepNames,
      );

      expect(settings.toMap(), {
        'schemaVersion': 1,
        'logDirectory': '/var/log/dry_devil',
        'logLevel': 'debug',
        'debugHttpEnabled': true,
        'debugHttpPort': 8080,
        'remoteApiEnabled': true,
        'remoteHttpsEnabled': true,
        'remoteAuthEnabled': false,
        'remoteApiToken': 'abc123',
        'remoteHttpPort': 9000,
        'remoteHttpsPort': 9001,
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

    test('parses every remote access field', () {
      final settings = AppSettings.fromMap({
        'remoteApiEnabled': true,
        'remoteHttpsEnabled': true,
        'remoteAuthEnabled': false,
        'remoteApiToken': 'token-value',
        'remoteHttpPort': 9000,
        'remoteHttpsPort': 9001,
      });

      expect(settings.remoteApiEnabled, isTrue);
      expect(settings.remoteHttpsEnabled, isTrue);
      expect(settings.remoteAuthEnabled, isFalse);
      expect(settings.remoteApiToken, 'token-value');
      expect(settings.remoteHttpPort, 9000);
      expect(settings.remoteHttpsPort, 9001);
    });

    test('round-trips the remote access fields', () {
      const settings = AppSettings(
        remoteApiEnabled: true,
        remoteHttpsEnabled: true,
        remoteAuthEnabled: false,
        remoteApiToken: 'roundtrip-token',
        remoteHttpPort: 9000,
        remoteHttpsPort: 9001,
      );

      expect(AppSettings.fromMap(settings.toMap()), settings);
    });

    test('tolerates wrong remote field types', () {
      final settings = AppSettings.fromMap({
        'remoteApiEnabled': 'true',
        'remoteHttpsEnabled': 1,
        'remoteAuthEnabled': 'false',
        'remoteApiToken': 42,
        'remoteHttpPort': '8766',
        'remoteHttpsPort': 8766.0,
      });

      expect(settings.remoteApiEnabled, isFalse);
      expect(settings.remoteHttpsEnabled, isFalse);
      expect(settings.remoteAuthEnabled, isTrue);
      expect(settings.remoteApiToken, '');
      expect(settings.remoteHttpPort, 8766);
      expect(settings.remoteHttpsPort, 8767);
    });

    test('accepts only integer remote ports in the valid range', () {
      for (final port in <Object?>[0, 65536, -1, 1.5, '8080', null]) {
        final settings = AppSettings.fromMap({'remoteHttpPort': port});

        expect(settings.remoteHttpPort, AppSettings.defaultRemoteHttpPort);
      }
      expect(AppSettings.fromMap({'remoteHttpPort': 1}).remoteHttpPort, 1);
      expect(
        AppSettings.fromMap({'remoteHttpPort': 65535}).remoteHttpPort,
        65535,
      );
      expect(AppSettings.fromMap({'remoteHttpsPort': 1}).remoteHttpsPort, 1);
      expect(
        AppSettings.fromMap({'remoteHttpsPort': 65535}).remoteHttpsPort,
        65535,
      );
    });

    test('keeps the defaults when remote keys are absent', () {
      final settings = AppSettings.fromMap(const <String, Object?>{});

      expect(settings.remoteApiEnabled, isFalse);
      expect(settings.remoteHttpsEnabled, isFalse);
      expect(settings.remoteAuthEnabled, isTrue);
      expect(settings.remoteApiToken, '');
      expect(settings.remoteHttpPort, 8766);
      expect(settings.remoteHttpsPort, 8767);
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
      expect(settings.remoteApiEnabled, isFalse);
      expect(settings.remoteAuthEnabled, isTrue);
      expect(settings.remoteHttpPort, 8766);
      expect(settings.remoteHttpsPort, 8767);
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

    test('updates the remote access fields', () {
      final updated = original.copyWith(
        remoteApiEnabled: true,
        remoteHttpsEnabled: true,
        remoteAuthEnabled: false,
        remoteApiToken: 'new-token',
        remoteHttpPort: 9000,
        remoteHttpsPort: 9001,
      );

      expect(updated.remoteApiEnabled, isTrue);
      expect(updated.remoteHttpsEnabled, isTrue);
      expect(updated.remoteAuthEnabled, isFalse);
      expect(updated.remoteApiToken, 'new-token');
      expect(updated.remoteHttpPort, 9000);
      expect(updated.remoteHttpsPort, 9001);
      expect(updated.logDirectory, '/old');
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
        false,
        false,
        true,
        '',
        8766,
        8767,
        NmapAssistLevel.pingSweep,
        null,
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
