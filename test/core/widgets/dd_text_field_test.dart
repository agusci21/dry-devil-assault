import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_text_field.dart';

import '../../test_helpers.dart';

void main() {
  testWidgets('accepts input and reports changes', (tester) async {
    String? value;
    await tester.pumpWidget(
      wrap(
        DdTextField(
          label: 'Target',
          hint: '192.168.1.0/24',
          helper: 'one or more',
          onChanged: (text) => value = text,
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '192.168.1.1');
    expect(value, '192.168.1.1');
    expect(find.text('Target'), findsOneWidget);
    expect(find.text('192.168.1.0/24'), findsOneWidget);
    expect(find.text('one or more'), findsOneWidget);
  });

  testWidgets('applies a new initial value when it changes externally', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const DdTextField(label: 'Target', initialValue: 'a')),
    );
    TextField field() => tester.widget<TextField>(find.byType(TextField));
    expect(field().controller!.text, 'a');

    await tester.pumpWidget(
      wrap(const DdTextField(label: 'Target', initialValue: 'b')),
    );
    expect(field().controller!.text, 'b');
  });

  testWidgets('does not overwrite while focused', (tester) async {
    await tester.pumpWidget(
      wrap(const DdTextField(label: 'Target', initialValue: 'a')),
    );
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'typed');
    await tester.pumpWidget(
      wrap(const DdTextField(label: 'Target', initialValue: 'external')),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'typed');
  });

  testWidgets('supports disabled and multiline fields', (tester) async {
    await tester.pumpWidget(
      wrap(
        const DdTextField(
          label: 'Disabled',
          enabled: false,
          maxLines: 3,
          keyboardType: TextInputType.multiline,
        ),
      ),
    );

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.enabled, isFalse);
    expect(field.maxLines, 3);
    expect(field.keyboardType, TextInputType.multiline);
  });
}
