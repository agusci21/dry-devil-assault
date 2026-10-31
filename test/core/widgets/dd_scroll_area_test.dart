import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Center(child: SizedBox(width: 320, height: 180, child: child)),
    ),
  );
}

Widget _longContent() {
  return Column(
    children: [
      for (var i = 0; i < 20; i++) SizedBox(height: 40, child: Text('line $i')),
    ],
  );
}

void main() {
  testWidgets('scrolls with the control buttons', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrap(DdScrollArea(controller: controller, child: _longContent())),
    );
    await tester.pumpAndSettle();

    DdIconButton button(IconData icon) =>
        tester.widget<DdIconButton>(find.widgetWithIcon(DdIconButton, icon));

    expect(button(Icons.keyboard_arrow_up).onPressed, isNull);
    expect(button(Icons.keyboard_arrow_down).onPressed, isNotNull);

    final step = controller.position.viewportDimension * 0.8 / 3;

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(step, 0.01));

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(step * 2, 0.01));

    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(step, 0.01));

    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });

  testWidgets('disables the down button at the end', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrap(DdScrollArea(controller: controller, child: _longContent())),
    );
    await tester.pumpAndSettle();

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();

    final down = tester.widget<DdIconButton>(
      find.widgetWithIcon(DdIconButton, Icons.keyboard_arrow_down),
    );
    expect(down.onPressed, isNull);
    final up = tester.widget<DdIconButton>(
      find.widgetWithIcon(DdIconButton, Icons.keyboard_arrow_up),
    );
    expect(up.onPressed, isNotNull);
  });

  testWidgets('content that fits disables both buttons', (tester) async {
    await tester.pumpWidget(_wrap(const DdScrollArea(child: Text('short'))));
    await tester.pumpAndSettle();

    for (final icon in [Icons.keyboard_arrow_up, Icons.keyboard_arrow_down]) {
      final button = tester.widget<DdIconButton>(
        find.widgetWithIcon(DdIconButton, icon),
      );
      expect(button.onPressed, isNull);
    }
  });

  testWidgets('hides controls when requested and content fits', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const DdScrollArea(
          hideControlsWhenNotScrollable: true,
          child: Text('short'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
  });

  testWidgets('shows controls again when requested and content overflows', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        DdScrollArea(
          hideControlsWhenNotScrollable: true,
          child: _longContent(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.keyboard_arrow_up), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
  });

  testWidgets('owns and disposes an internal controller', (tester) async {
    await tester.pumpWidget(_wrap(DdScrollArea(child: _longContent())));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports explicit padding', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const DdScrollArea(padding: EdgeInsets.all(8), child: Text('padded')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('padded'), findsOneWidget);
  });
}
