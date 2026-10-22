import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_number_spinner.dart';
import 'package:dry_devil/core/widgets/dd_repeat_icon_button.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('DdRepeatIconButton', () {
    testWidgets('a tap invokes onPressed once', (tester) async {
      var taps = 0;
      final repeats = <int>[];
      await tester.pumpWidget(
        _wrap(
          DdRepeatIconButton(
            icon: Icons.add,
            semanticLabel: 'Add',
            onPressed: () => taps++,
            onRepeat: repeats.add,
          ),
        ),
      );

      await tester.tap(find.byType(DdRepeatIconButton));
      await tester.pump();

      expect(taps, 1);
      expect(repeats, isEmpty);
    });

    testWidgets('holding repeats and accelerates', (tester) async {
      var taps = 0;
      final repeats = <int>[];
      await tester.pumpWidget(
        _wrap(
          DdRepeatIconButton(
            icon: Icons.add,
            onPressed: () => taps++,
            onRepeat: repeats.add,
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(DdRepeatIconButton)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      for (var tick = 0; tick < 25; tick++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(taps, 0);
      expect(repeats.length, greaterThan(10));
      expect(repeats.first, 1);
      expect(repeats, contains(5));
      expect(repeats, contains(10));
    });

    testWidgets('holding without onRepeat repeats onPressed', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(DdRepeatIconButton(icon: Icons.add, onPressed: () => taps++)),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(DdRepeatIconButton)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 200));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(taps, greaterThan(1));
    });

    testWidgets('moving the pointer cancels the gesture', (tester) async {
      var taps = 0;
      final repeats = <int>[];
      await tester.pumpWidget(
        _wrap(
          DdRepeatIconButton(
            icon: Icons.add,
            onPressed: () => taps++,
            onRepeat: repeats.add,
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(DdRepeatIconButton)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(taps, 0);
      expect(repeats, isEmpty);
    });

    testWidgets('cancelling the pointer does not tap', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(DdRepeatIconButton(icon: Icons.add, onPressed: () => taps++)),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(DdRepeatIconButton)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.cancel();
      await tester.pumpAndSettle();

      expect(taps, 0);
    });

    testWidgets('disposing during a hold cancels the timers', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(
          DdRepeatIconButton(
            icon: Icons.add,
            onPressed: () => taps++,
            onRepeat: (_) {},
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(DdRepeatIconButton)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await gesture.up();

      expect(taps, 0);
    });
  });

  group('DdNumberSpinner', () {
    testWidgets('renders a display and reports tap steps', (tester) async {
      final steps = <int>[];
      await tester.pumpWidget(
        _wrap(
          DdNumberSpinner(
            display: '42',
            label: 'edad',
            upKey: const ValueKey<String>('up'),
            downKey: const ValueKey<String>('down'),
            onStep: steps.add,
          ),
        ),
      );

      expect(find.text('42'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('up')));
      await tester.tap(find.byKey(const ValueKey<String>('down')));
      await tester.pump();

      expect(steps, [1, -1]);
    });

    testWidgets('holding an arrow repeats the step', (tester) async {
      final steps = <int>[];
      await tester.pumpWidget(
        _wrap(DdNumberSpinner(display: '0', onStep: steps.add)),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.keyboard_arrow_up)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 160));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(steps.length, greaterThan(1));
      expect(steps.every((step) => step > 0), isTrue);

      steps.clear();
      final down = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.keyboard_arrow_down)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 160));
      await down.up();
      await tester.pumpAndSettle();

      expect(steps.length, greaterThan(1));
      expect(steps.every((step) => step < 0), isTrue);
    });
    testWidgets('a slower repeat interval produces fewer steps', (
      tester,
    ) async {
      Future<int> holdSteps(Duration interval) async {
        final steps = <int>[];
        await tester.pumpWidget(
          _wrap(
            DdNumberSpinner(
              display: '0',
              repeatInterval: interval,
              onStep: steps.add,
            ),
          ),
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.byIcon(Icons.keyboard_arrow_up)),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 480));
        await gesture.up();
        await tester.pumpAndSettle();
        return steps.length;
      }

      final fastSteps = await holdSteps(const Duration(milliseconds: 80));
      final slowSteps = await holdSteps(const Duration(milliseconds: 240));

      expect(slowSteps, lessThan(fastSteps));
    });
  });
}
