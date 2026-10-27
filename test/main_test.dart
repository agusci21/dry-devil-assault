import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/app.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/main.dart' as app;

/// Settings store that fails so the boot falls back to the defaults.
final class _ThrowingSettingsStore implements ISettingsStore {
  @override
  Future<Map<String, Object?>?> read() async =>
      throw StateError('box corrupta');

  @override
  Future<void> write(Map<String, Object?> values) async {}
}

void main() {
  testWidgets('main() boots the app widget tree', (tester) async {
    // The debug console binds a real port; widget tests stay offline.
    await tester.runAsync(() => app.main(startDebugHttp: false));
    await tester.pump();

    expect(find.byType(DryDevilApp), findsOneWidget);
  });

  testWidgets('main() falls back to defaults when settings cannot be read', (
    tester,
  ) async {
    await tester.runAsync(
      () => app.main(
        startDebugHttp: false,
        settingsStore: _ThrowingSettingsStore(),
      ),
    );
    await tester.pump();

    expect(find.byType(DryDevilApp), findsOneWidget);
  });
}
