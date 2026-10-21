import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_dpad.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';

import '../../test_helpers.dart';

void main() {
  group('DdProgress', () {
    testWidgets('renders without a label', (tester) async {
      await tester.pumpWidget(wrap(const DdProgress()));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('renders with a label', (tester) async {
      await tester.pumpWidget(wrap(const DdProgress(label: 'loading')));
      expect(find.text('loading'), findsOneWidget);
    });
  });

  group('DdAlert', () {
    testWidgets('renders the message without a retry action', (tester) async {
      await tester.pumpWidget(wrap(const DdAlert(message: 'oops')));
      expect(find.text('oops'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
    });

    testWidgets('renders and invokes the retry action', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        wrap(DdAlert(message: 'oops', onRetry: () => retried = true)),
      );
      expect(find.text('Reintentar'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      expect(retried, isTrue);
    });

    testWidgets('stacks the retry action on the 480x320 LCD', (tester) async {
      setViewport(tester, const Size(480, 320));
      var retried = false;
      await tester.pumpWidget(
        wrap(DdAlert(message: 'oops', onRetry: () => retried = true)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reintentar'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      expect(retried, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('DdDpad', () {
    testWidgets('invokes all directional callbacks', (tester) async {
      var up = false;
      var down = false;
      var left = false;
      var right = false;
      var ok = false;

      await tester.pumpWidget(
        wrap(
          DdDpad(
            onUp: () => up = true,
            onDown: () => down = true,
            onLeft: () => left = true,
            onRight: () => right = true,
            onOk: () => ok = true,
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
      await tester.tap(find.byIcon(Icons.keyboard_arrow_left));
      await tester.tap(find.byIcon(Icons.keyboard_arrow_right));
      await tester.tap(find.byIcon(Icons.check));

      expect(up, isTrue);
      expect(down, isTrue);
      expect(left, isTrue);
      expect(right, isTrue);
      expect(ok, isTrue);
    });

    testWidgets('renders with null callbacks', (tester) async {
      await tester.pumpWidget(wrap(const DdDpad()));
      expect(find.byIcon(Icons.keyboard_arrow_up), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_left), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_right), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });
  });
}
