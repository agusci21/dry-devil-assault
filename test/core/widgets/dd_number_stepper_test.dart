import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_number_stepper.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  testWidgets('renders label and value and reports single steps', (
    tester,
  ) async {
    final steps = <int>[];
    await tester.pumpWidget(
      _wrap(
        DdNumberStepper(
          label: 'Cantidad',
          display: '10',
          decrementKey: const ValueKey<String>('dec'),
          incrementKey: const ValueKey<String>('inc'),
          onStep: steps.add,
        ),
      ),
    );

    expect(find.text('Cantidad'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('inc')));
    await tester.tap(find.byKey(const ValueKey<String>('dec')));
    await tester.pump();

    expect(steps, [1, -1]);
  });

  testWidgets('holding the buttons accelerates in both directions', (
    tester,
  ) async {
    final steps = <int>[];
    await tester.pumpWidget(
      _wrap(
        DdNumberStepper(
          label: 'Cantidad',
          display: '10',
          incrementKey: const ValueKey<String>('inc'),
          decrementKey: const ValueKey<String>('dec'),
          onStep: steps.add,
        ),
      ),
    );

    final plus = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey<String>('inc'))),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 800));
    await plus.up();
    await tester.pumpAndSettle();

    expect(steps.length, greaterThan(5));
    expect(steps.every((step) => step > 0), isTrue);

    steps.clear();
    final minus = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey<String>('dec'))),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 800));
    await minus.up();
    await tester.pumpAndSettle();

    expect(steps.length, greaterThan(5));
    expect(steps.every((step) => step < 0), isTrue);
  });
}
