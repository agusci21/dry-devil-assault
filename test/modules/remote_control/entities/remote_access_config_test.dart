import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

void main() {
  group('RemoteAccessConfig', () {
    test('exposes safe defaults', () {
      const config = RemoteAccessConfig();

      expect(config.enabled, isFalse);
      expect(config.httpsEnabled, isFalse);
      expect(config.authEnabled, isTrue);
      expect(config.token, '');
      expect(config.httpPort, AppSettings.defaultRemoteHttpPort);
      expect(config.httpsPort, AppSettings.defaultRemoteHttpsPort);
    });

    test('projects the persisted settings', () {
      const settings = AppSettings(
        remoteApiEnabled: true,
        remoteHttpsEnabled: true,
        remoteAuthEnabled: false,
        remoteApiToken: 'secret',
        remoteHttpPort: 9000,
        remoteHttpsPort: 9001,
      );

      final config = RemoteAccessConfig.fromSettings(settings);

      expect(
        config,
        const RemoteAccessConfig(
          enabled: true,
          httpsEnabled: true,
          authEnabled: false,
          token: 'secret',
          httpPort: 9000,
          httpsPort: 9001,
        ),
      );
    });

    test('applies itself without clobbering unrelated settings', () {
      const settings = AppSettings(
        logDirectory: '/var/log/dry_devil',
        debugHttpPort: 8080,
      );
      const config = RemoteAccessConfig(
        enabled: true,
        httpsEnabled: true,
        authEnabled: false,
        token: 'secret',
        httpPort: 9000,
        httpsPort: 9001,
      );

      final updated = config.applyTo(settings);

      expect(updated.logDirectory, '/var/log/dry_devil');
      expect(updated.debugHttpPort, 8080);
      expect(updated.remoteApiEnabled, isTrue);
      expect(updated.remoteHttpsEnabled, isTrue);
      expect(updated.remoteAuthEnabled, isFalse);
      expect(updated.remoteApiToken, 'secret');
      expect(updated.remoteHttpPort, 9000);
      expect(updated.remoteHttpsPort, 9001);
      expect(RemoteAccessConfig.fromSettings(updated), config);
    });

    test('reports whether a non-blank token exists', () {
      expect(const RemoteAccessConfig().hasToken, isFalse);
      expect(const RemoteAccessConfig(token: '   ').hasToken, isFalse);
      expect(const RemoteAccessConfig(token: 'abc').hasToken, isTrue);
      expect(const RemoteAccessConfig(token: 'abc').effectiveToken, 'abc');
      expect(const RemoteAccessConfig().effectiveToken, '');
    });

    test('copyWith updates only the provided fields', () {
      const original = RemoteAccessConfig(
        enabled: true,
        httpsEnabled: false,
        authEnabled: true,
        token: 'old',
        httpPort: 9000,
        httpsPort: 9001,
      );

      expect(original.copyWith(), original);

      final updated = original.copyWith(
        enabled: false,
        httpsEnabled: true,
        authEnabled: false,
        token: 'new',
        httpPort: 9100,
        httpsPort: 9101,
      );

      expect(
        updated,
        const RemoteAccessConfig(
          enabled: false,
          httpsEnabled: true,
          authEnabled: false,
          token: 'new',
          httpPort: 9100,
          httpsPort: 9101,
        ),
      );
    });

    test('compares every field by value', () {
      const config = RemoteAccessConfig(token: 'abc');
      const same = RemoteAccessConfig(token: 'abc');

      expect(config, same);
      expect(config.hashCode, same.hashCode);
      expect(config.props, [false, false, true, 'abc', 8766, 8767]);
      expect(config, isNot(const RemoteAccessConfig(token: 'other')));
      expect(config, isNot(const RemoteAccessConfig(enabled: true)));
      expect(config, isNot(const RemoteAccessConfig(httpsEnabled: true)));
      expect(config, isNot(const RemoteAccessConfig(authEnabled: false)));
      expect(config, isNot(const RemoteAccessConfig(httpPort: 1)));
      expect(config, isNot(const RemoteAccessConfig(httpsPort: 1)));
    });
  });
}
