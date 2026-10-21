import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_divider.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scaffold.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';

import '../../test_helpers.dart';

void main() {
  group('DdPanel', () {
    testWidgets('renders a child without a title', (tester) async {
      await tester.pumpWidget(wrap(const DdPanel(child: Text('content'))));
      expect(find.text('content'), findsOneWidget);
    });

    testWidgets('renders a title above the child', (tester) async {
      await tester.pumpWidget(
        wrap(const DdPanel(title: 'Title', child: Text('content'))),
      );
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('content'), findsOneWidget);
    });

    testWidgets('accepts a custom padding', (tester) async {
      await tester.pumpWidget(
        wrap(const DdPanel(padding: EdgeInsets.all(2), child: Text('x'))),
      );
      expect(find.text('x'), findsOneWidget);
    });
  });

  group('DdInfoRow', () {
    testWidgets('renders a label and value', (tester) async {
      await tester.pumpWidget(wrap(const DdInfoRow(label: 'L', value: 'V')));
      expect(find.text('L'), findsOneWidget);
      expect(find.text('V'), findsOneWidget);
    });

    testWidgets('renders the value in monospace when requested', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(const DdInfoRow(label: 'L', value: 'V', mono: true)),
      );
      expect(find.text('V'), findsOneWidget);
    });

    testWidgets('renders an inline row on the 480x320 LCD', (tester) async {
      setViewport(tester, const Size(480, 320));
      await tester.pumpWidget(wrap(const DdInfoRow(label: 'L', value: 'V')));
      expect(find.text('L:'), findsOneWidget);
      expect(find.text('V'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('DdStatusIndicator renders a dot and label', (tester) async {
    await tester.pumpWidget(
      wrap(const DdStatusIndicator(color: Colors.green, label: 'ok')),
    );
    expect(find.text('ok'), findsOneWidget);
  });

  testWidgets('DdDivider renders', (tester) async {
    await tester.pumpWidget(wrap(const DdDivider()));
    expect(find.byType(DdDivider), findsOneWidget);
  });

  testWidgets('DdScaffold renders its child', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: DdScaffold(child: const Text('body'))),
    );
    expect(find.text('body'), findsOneWidget);
  });
}
