import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_number_stepper.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  testWidgets('nullable stepper moves between Auto and the range', (
    tester,
  ) async {
    var value = '';
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => NmapNumberStepper(
            id: 'tries',
            label: 'Intentos',
            value: value,
            min: 1,
            max: 3,
            onChanged: (next) => setState(() => value = next),
          ),
        ),
      ),
    );

    expect(find.text('Auto'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('nmap-tries-inc')));
    await tester.pumpAndSettle();
    expect(value, '1');
    await tester.tap(find.byKey(const ValueKey<String>('nmap-tries-inc')));
    await tester.pumpAndSettle();
    expect(value, '2');
    await tester.tap(find.byKey(const ValueKey<String>('nmap-tries-inc')));
    await tester.pumpAndSettle();
    expect(value, '3');
    await tester.tap(find.byKey(const ValueKey<String>('nmap-tries-inc')));
    await tester.pumpAndSettle();
    expect(value, '3');

    await tester.tap(find.byKey(const ValueKey<String>('nmap-tries-dec')));
    await tester.pumpAndSettle();
    expect(value, '2');
    await tester.tap(find.byKey(const ValueKey<String>('nmap-tries-dec')));
    await tester.pumpAndSettle();
    expect(value, '1');
    await tester.tap(find.byKey(const ValueKey<String>('nmap-tries-dec')));
    await tester.pumpAndSettle();
    expect(value, '');
    expect(find.text('Auto'), findsOneWidget);
  });

  testWidgets('non-nullable stepper uses its fallback and respects bounds', (
    tester,
  ) async {
    var value = '';
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => NmapNumberStepper(
            id: 'ports',
            label: 'Puertos',
            value: value,
            min: 1,
            max: 300,
            step: 100,
            nullable: false,
            fallback: 100,
            onChanged: (next) => setState(() => value = next),
          ),
        ),
      ),
    );

    expect(find.text('100'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('nmap-ports-inc')));
    await tester.pumpAndSettle();
    expect(value, '200');
    await tester.tap(find.byKey(const ValueKey<String>('nmap-ports-inc')));
    await tester.pumpAndSettle();
    expect(value, '300');
    await tester.tap(find.byKey(const ValueKey<String>('nmap-ports-inc')));
    await tester.pumpAndSettle();
    expect(value, '300');
    await tester.tap(find.byKey(const ValueKey<String>('nmap-ports-dec')));
    await tester.pumpAndSettle();
    expect(value, '200');
  });

  testWidgets('non-nullable empty value can also step down to the minimum', (
    tester,
  ) async {
    var value = '';
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => NmapNumberStepper(
            id: 'empty',
            label: 'Vacío',
            value: value,
            min: 1,
            max: 10,
            step: 1,
            nullable: false,
            fallback: 2,
            onChanged: (next) => setState(() => value = next),
          ),
        ),
      ),
    );

    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('nmap-empty-dec')));
    await tester.pumpAndSettle();
    expect(value, '1');
  });
}
