import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';

import '../../test_helpers.dart';

void main() {
  testWidgets('starts collapsed and toggles its body', (tester) async {
    var expanded = false;
    await tester.pumpWidget(
      wrap(
        DdExpansionPanel(
          title: 'Options',
          subtitle: 'subtitle',
          icon: Icons.settings,
          onExpansionChanged: (value) => expanded = value,
          child: const Text('body'),
        ),
      ),
    );

    expect(find.text('Options'), findsOneWidget);
    expect(find.text('subtitle'), findsOneWidget);
    expect(find.byIcon(Icons.settings), findsOneWidget);
    expect(find.text('body'), findsNothing);

    await tester.tap(find.text('Options'));
    await tester.pumpAndSettle();
    expect(find.text('body'), findsOneWidget);
    expect(expanded, isTrue);

    await tester.tap(find.text('Options'));
    await tester.pumpAndSettle();
    expect(find.text('body'), findsNothing);
    expect(expanded, isFalse);
  });

  testWidgets('can start expanded', (tester) async {
    await tester.pumpWidget(
      wrap(
        const DdExpansionPanel(
          title: 'Open',
          initiallyExpanded: true,
          child: Text('visible'),
        ),
      ),
    );

    expect(find.text('visible'), findsOneWidget);
  });
}
