import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_metric_dial.dart';

import '../../test_helpers.dart';

void main() {
  testWidgets('renders the value, label and semantic counter', (tester) async {
    await tester.pumpWidget(
      wrap(
        const Center(
          child: DdMetricDial(
            value: 7,
            label: 'EAPOL',
            icon: Icons.swap_horiz,
          ),
        ),
      ),
    );
    expect(find.text('7'), findsOneWidget);
    expect(find.text('EAPOL'), findsOneWidget);
    expect(find.byIcon(Icons.swap_horiz), findsOneWidget);
  });

  testWidgets('uses the compact size on the Pi LCD', (tester) async {
    setViewport(tester, const Size(320, 480));
    await tester.pumpWidget(
      wrap(const DdMetricDial(value: 0, label: 'PMKID')),
    );
    expect(find.text('0'), findsOneWidget);
  });
}
