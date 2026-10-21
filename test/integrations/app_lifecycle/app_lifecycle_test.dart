import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/app_lifecycle/app_lifecycle.dart';

void main() {
  group('AppLifecycle', () {
    test('close invokes the injected exit with code 0', () {
      int? captured;
      final lifecycle = AppLifecycle(exitProcess: (code) => captured = code);

      lifecycle.close();

      expect(captured, 0);
    });
  });
}
