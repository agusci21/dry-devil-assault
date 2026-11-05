import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_api_status.dart';

void main() {
  group('RemoteApiStatus', () {
    test('starts stopped with a default configuration', () {
      const status = RemoteApiStatus();

      expect(status.running, isFalse);
      expect(status.port, isNull);
      expect(status.scheme, isNull);
      expect(status.config, const RemoteAccessConfig());
      expect(status.props, [false, null, null, const RemoteAccessConfig()]);
    });

    test('compares by value', () {
      const config = RemoteAccessConfig(enabled: true);
      const first = RemoteApiStatus(
        running: true,
        port: 8766,
        scheme: 'http',
        config: config,
      );
      const second = RemoteApiStatus(
        running: true,
        port: 8766,
        scheme: 'http',
        config: config,
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(first, isNot(const RemoteApiStatus()));
    });
  });
}
