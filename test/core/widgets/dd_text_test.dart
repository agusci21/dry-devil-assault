import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_text.dart';

import '../../test_helpers.dart';

void main() {
  testWidgets('renders every variant', (tester) async {
    await tester.pumpWidget(
      wrap(
        const Column(
          children: [
            DdText('a', variant: DdTextVariant.title),
            DdText('b', variant: DdTextVariant.heading),
            DdText('c', variant: DdTextVariant.body),
            DdText('d', variant: DdTextVariant.label),
            DdText('e', variant: DdTextVariant.caption),
            DdText('f', variant: DdTextVariant.mono),
          ],
        ),
      ),
    );

    for (final s in ['a', 'b', 'c', 'd', 'e', 'f']) {
      expect(find.text(s), findsOneWidget);
    }
  });

  testWidgets('applies a color override', (tester) async {
    await tester.pumpWidget(wrap(const DdText('x', color: Colors.red)));
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.style?.color, Colors.red);
  });

  testWidgets('default body variant applies no color', (tester) async {
    await tester.pumpWidget(wrap(const DdText('x')));
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.style?.color, isNull);
    expect(text.style?.fontSize, 16);
  });

  testWidgets('forwards alignment, maxLines and overflow', (tester) async {
    await tester.pumpWidget(
      wrap(
        const DdText(
          'x',
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.textAlign, TextAlign.center);
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('uses compact typography on the 480x320 LCD', (tester) async {
    setViewport(tester, const Size(480, 320));
    await tester.pumpWidget(wrap(const DdText('x')));
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.style?.fontSize, 14);
  });
}
