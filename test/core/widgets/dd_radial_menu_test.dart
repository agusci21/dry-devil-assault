import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_radial_menu.dart';

import '../../test_helpers.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('renders a corner menu and closes before running an action', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    var closed = 0;
    var opened = 0;

    await tester.pumpWidget(
      _wrap(
        DdRadialMenu(
          onClose: () => closed++,
          actions: [
            DdRadialAction(
              icon: Icons.view_list,
              label: 'Lista de hosts',
              selected: true,
              onPressed: () => opened++,
            ),
            DdRadialAction(
              icon: Icons.power_settings_new,
              label: 'Apagar',
              danger: true,
              onPressed: () => opened++,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.close), findsOneWidget);
    final closeCenter = tester.getCenter(find.byIcon(Icons.close));
    expect(closeCenter.dx, greaterThan(400));
    expect(closeCenter.dy, lessThan(80));

    await tester.tap(find.byIcon(Icons.view_list));
    await tester.pumpAndSettle();
    expect(closed, 1);
    expect(opened, 1);
  });

  testWidgets('renders a single action and ignores disabled actions', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    var closed = 0;

    await tester.pumpWidget(
      _wrap(
        DdRadialMenu(
          onClose: () => closed++,
          actions: const [
            DdRadialAction(
              icon: Icons.terminal,
              label: 'Consola',
              onPressed: null,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.terminal), findsOneWidget);
    await tester.tap(find.byIcon(Icons.terminal));
    await tester.pumpAndSettle();
    expect(closed, 0);
  });

  testWidgets('closes from the scrim and from the center button', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    var closed = 0;

    await tester.pumpWidget(
      _wrap(DdRadialMenu(onClose: () => closed++, actions: const [])),
    );
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(80, 240));
    await tester.pumpAndSettle();
    expect(closed, 1);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(closed, 2);
  });
}
