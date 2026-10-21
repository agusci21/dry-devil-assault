import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/app.dart';
import 'package:dry_devil/main.dart' as app;

void main() {
  testWidgets('main() boots the app widget tree', (tester) async {
    await tester.runAsync(() => app.main());
    await tester.pump();

    expect(find.byType(DryDevilApp), findsOneWidget);
  });
}
