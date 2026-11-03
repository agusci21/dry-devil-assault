import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_speed_dial.dart';

import '../../test_helpers.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  testWidgets('opens without a scrim and closes after running an action', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    var opened = 0;

    await tester.pumpWidget(
      _wrap(
        DdSpeedDial(
          badge: true,
          actions: [
            DdSpeedDialAction(
              icon: Icons.view_list,
              label: 'Lista de hosts',
              selected: true,
              onPressed: () => opened++,
            ),
            DdSpeedDialAction(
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

    expect(find.byIcon(Icons.apps), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byIcon(Icons.view_list), findsNothing);
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byIcon(Icons.view_list), findsOneWidget);
    expect(find.byIcon(Icons.power_settings_new), findsOneWidget);
    expect(find.text('Lista de hosts'), findsOneWidget);
    expect(find.text('Apagar'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.view_list));
    await tester.pumpAndSettle();

    expect(opened, 1);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byIcon(Icons.apps), findsOneWidget);
    expect(find.byIcon(Icons.view_list), findsNothing);
  });

  testWidgets(
    'closes programmatically and styles selected and danger actions',
    (tester) async {
      setViewport(tester, const Size(480, 320));
      final openCloseDial = ValueNotifier<bool>(false);
      addTearDown(openCloseDial.dispose);

      await tester.pumpWidget(
        _wrap(
          DdSpeedDial(
            openCloseDial: openCloseDial,
            actions: const [
              DdSpeedDialAction(
                icon: Icons.view_list,
                label: 'Lista de hosts',
                selected: true,
                onPressed: null,
              ),
              DdSpeedDialAction(
                icon: Icons.power_settings_new,
                label: 'Apagar',
                danger: true,
                onPressed: null,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.apps));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.close), findsOneWidget);

      final backgrounds = tester
          .widgetList<FloatingActionButton>(find.byType(FloatingActionButton))
          .map((button) => button.backgroundColor);
      expect(backgrounds, contains(AppColors.primary));
      expect(backgrounds, contains(AppColors.danger));

      final foregrounds = tester
          .widgetList<FloatingActionButton>(find.byType(FloatingActionButton))
          .map((button) => button.foregroundColor);
      expect(foregrounds, contains(AppColors.onPrimary));
      expect(foregrounds, contains(AppColors.onDanger));

      openCloseDial.value = false;
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byIcon(Icons.apps), findsOneWidget);
      expect(find.byIcon(Icons.view_list), findsNothing);
    },
  );

  testWidgets('uses the default trigger semantics label', (tester) async {
    final semantics = tester.ensureSemantics();
    setViewport(tester, const Size(480, 320));

    await tester.pumpWidget(
      _wrap(
        DdSpeedDial(
          actions: const [
            DdSpeedDialAction(
              icon: Icons.view_list,
              label: 'Lista de hosts',
              onPressed: null,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Abrir acciones del escaneo'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('Cerrar acciones del escaneo'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('accepts a custom trigger semantics label', (tester) async {
    final semantics = tester.ensureSemantics();
    setViewport(tester, const Size(480, 320));

    await tester.pumpWidget(
      _wrap(
        DdSpeedDial(
          semanticsLabel: 'Abrir panel de red',
          actions: const [
            DdSpeedDialAction(
              icon: Icons.view_list,
              label: 'Lista de hosts',
              onPressed: null,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Abrir panel de red'), findsOneWidget);
    expect(find.bySemanticsLabel('Abrir acciones del escaneo'), findsNothing);

    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Cerrar panel de red'), findsOneWidget);
    semantics.dispose();
  });
}
