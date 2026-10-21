import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';

import '../../test_helpers.dart';

void main() {
  group('DdButton', () {
    testWidgets('invokes onPressed when tapped', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(DdButton(label: 'Go', onPressed: () => tapped = true)),
      );
      await tester.tap(find.byType(DdButton));
      expect(tapped, isTrue);
    });

    testWidgets('renders an icon when provided', (tester) async {
      await tester.pumpWidget(
        wrap(DdButton(label: 'Go', onPressed: () {}, icon: Icons.radar)),
      );
      expect(find.byIcon(Icons.radar), findsOneWidget);
    });

    testWidgets('renders a selected button', (tester) async {
      await tester.pumpWidget(
        wrap(DdButton(label: 'Go', onPressed: () {}, selected: true)),
      );
      expect(find.text('Go'), findsOneWidget);
    });

    testWidgets('renders a dense button', (tester) async {
      await tester.pumpWidget(
        wrap(DdButton(label: 'Go', onPressed: () {}, dense: true)),
      );
      expect(find.text('Go'), findsOneWidget);
    });

    testWidgets('renders a disabled button without a tap handler', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(const DdButton(label: 'Go', onPressed: null)),
      );
      final ink = tester.widget<InkWell>(find.byType(InkWell));
      expect(ink.onTap, isNull);
    });

    testWidgets('renders a danger button', (tester) async {
      await tester.pumpWidget(
        wrap(DdButton(label: 'Stop', onPressed: () {}, danger: true)),
      );
      final material = tester.widget<Material>(
        find
            .ancestor(of: find.text('Stop'), matching: find.byType(Material))
            .first,
      );
      expect(material.color, AppColors.danger);
      expect(find.text('Stop'), findsOneWidget);
    });
  });

  group('DdIconButton', () {
    testWidgets('invokes onPressed when tapped', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(DdIconButton(icon: Icons.menu, onPressed: () => tapped = true)),
      );
      await tester.tap(find.byType(DdIconButton));
      expect(tapped, isTrue);
    });

    testWidgets('renders selected with a custom size', (tester) async {
      await tester.pumpWidget(
        wrap(const DdIconButton(icon: Icons.menu, selected: true, size: 64)),
      );
      expect(find.byIcon(Icons.menu), findsOneWidget);
    });

    testWidgets('renders disabled without a tap handler', (tester) async {
      await tester.pumpWidget(wrap(const DdIconButton(icon: Icons.menu)));
      final ink = tester.widget<InkWell>(find.byType(InkWell));
      expect(ink.onTap, isNull);
    });
  });
}
