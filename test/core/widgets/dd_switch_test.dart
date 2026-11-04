import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';

import '../../test_helpers.dart';

void _ignore(bool value) {}

final class FakeSwitchHandler {
  final List<bool> values = <bool>[];

  void call(bool value) => values.add(value);
}

void main() {
  group('DdSwitch', () {
    testWidgets('renders the label and subtitle', (tester) async {
      setViewport(tester, const Size(1024, 768));
      await tester.pumpWidget(
        wrap(
          const DdSwitch(
            label: 'Wi-Fi',
            value: true,
            subtitle: 'Activar la radio inalámbrica',
            onChanged: _ignore,
          ),
        ),
      );

      expect(find.text('Wi-Fi'), findsOneWidget);
      expect(find.text('Activar la radio inalámbrica'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders without a subtitle on the 480x320 LCD', (
      tester,
    ) async {
      setViewport(tester, const Size(480, 320));
      await tester.pumpWidget(
        wrap(const DdSwitch(label: 'Wi-Fi', value: false, onChanged: _ignore)),
      );

      expect(find.text('Wi-Fi'), findsOneWidget);
      expect(find.byType(Switch), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reflects the current value on the switch', (tester) async {
      setViewport(tester, const Size(1024, 768));
      await tester.pumpWidget(
        wrap(const DdSwitch(label: 'Wi-Fi', value: true, onChanged: _ignore)),
      );
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

      await tester.pumpWidget(
        wrap(const DdSwitch(label: 'Wi-Fi', value: false, onChanged: _ignore)),
      );
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    });

    testWidgets('tapping the row reports the inverted value', (tester) async {
      setViewport(tester, const Size(1024, 768));
      final handler = FakeSwitchHandler();
      await tester.pumpWidget(
        wrap(DdSwitch(label: 'Wi-Fi', value: false, onChanged: handler.call)),
      );

      await tester.tap(find.text('Wi-Fi'));
      await tester.pump();

      expect(handler.values, [true]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping the switch reports the inverted value once', (
      tester,
    ) async {
      setViewport(tester, const Size(1024, 768));
      final handler = FakeSwitchHandler();
      await tester.pumpWidget(
        wrap(DdSwitch(label: 'Wi-Fi', value: true, onChanged: handler.call)),
      );

      await tester.tap(find.byType(Switch));
      await tester.pump();

      expect(handler.values, [false]);
    });

    testWidgets('does not respond when onChanged is null', (tester) async {
      setViewport(tester, const Size(1024, 768));
      await tester.pumpWidget(
        wrap(const DdSwitch(label: 'Wi-Fi', value: true)),
      );

      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);

      await tester.tap(find.text('Wi-Fi'));
      await tester.tap(find.byType(Switch), warnIfMissed: false);
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('exposes checked and enabled semantics', (tester) async {
      setViewport(tester, const Size(1024, 768));
      await tester.pumpWidget(
        wrap(
          const DdSwitch(
            label: 'Wi-Fi',
            value: true,
            subtitle: 'Activar la radio inalámbrica',
            onChanged: _ignore,
          ),
        ),
      );

      final finder = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Wi-Fi, Activar la radio inalámbrica',
      );
      expect(finder, findsOneWidget);

      final semantics = tester.widget<Semantics>(finder);
      expect(semantics.properties.checked, isTrue);
      expect(semantics.properties.button, isTrue);
      expect(semantics.properties.enabled, isTrue);
    });

    testWidgets('exposes disabled semantics when onChanged is null', (
      tester,
    ) async {
      setViewport(tester, const Size(1024, 768));
      await tester.pumpWidget(
        wrap(const DdSwitch(label: 'Wi-Fi', value: false)),
      );

      final finder = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == 'Wi-Fi',
      );
      expect(finder, findsOneWidget);

      final semantics = tester.widget<Semantics>(finder);
      expect(semantics.properties.checked, isFalse);
      expect(semantics.properties.enabled, isFalse);
    });

    testWidgets('keeps the minimum touch target height', (tester) async {
      setViewport(tester, const Size(1024, 768));
      await tester.pumpWidget(
        wrap(const DdSwitch(label: 'Wi-Fi', value: false, onChanged: _ignore)),
      );

      expect(
        tester.getSize(find.byType(DdSwitch)).height,
        greaterThanOrEqualTo(AppConstants.minTouchTarget),
      );
    });
  });
}
