import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_hold_button.dart';

import '../../test_helpers.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: AppTheme.dark(),
  home: Scaffold(
    body: Center(child: SizedBox(width: 320, child: child)),
  ),
);

Finder _target({Key? key}) {
  if (key != null) {
    return find.byKey(key);
  }
  return find.byType(DdHoldButton);
}

Future<TestGesture> _press(WidgetTester tester, {Key? key}) async {
  final gesture = await tester.startGesture(
    tester.getCenter(_target(key: key)),
  );
  await tester.pump();
  return gesture;
}

Future<void> _hold(WidgetTester tester, Duration duration) async {
  final gesture = await _press(tester);
  await tester.pump(duration);
  await gesture.up();
  await tester.pump();
}

Material _material(WidgetTester tester) {
  final finder = find.descendant(
    of: find.byType(DdHoldButton),
    matching: find.byType(Material),
  );
  return tester.widget<Material>(finder.first);
}

Semantics _semantics(WidgetTester tester) {
  final finder = find.descendant(
    of: find.byType(DdHoldButton),
    matching: find.byType(Semantics),
  );
  return tester.widget<Semantics>(finder.first);
}

double? _progress(WidgetTester tester) {
  final box = tester.widget<FractionallySizedBox>(
    find.byType(FractionallySizedBox),
  );
  return box.widthFactor;
}

void main() {
  testWidgets('renders label, icon and height', (tester) async {
    setViewport(tester, const Size(480, 320));
    await tester.pumpWidget(
      _wrap(
        DdHoldButton(
          label: 'Mantener para iniciar',
          icon: Icons.power_settings_new,
          onHold: () {},
        ),
      ),
    );

    expect(find.text('Mantener para iniciar'), findsOneWidget);
    expect(find.byIcon(Icons.power_settings_new), findsOneWidget);
    expect(
      tester.getSize(find.byType(DdHoldButton)).height,
      greaterThanOrEqualTo(AppConstants.minTouchTarget),
    );

    final semantics = _semantics(tester);
    expect(semantics.properties.label, 'Mantener para iniciar');
    expect(semantics.properties.button, isTrue);
    expect(semantics.properties.enabled, isTrue);
  });

  testWidgets('fires once after a full hold', (tester) async {
    setViewport(tester, const Size(480, 320));
    var calls = 0;
    await tester.pumpWidget(
      _wrap(DdHoldButton(label: 'Hold', onHold: () => calls++)),
    );

    final gesture = await _press(tester);
    await tester.pump(const Duration(milliseconds: 1400));
    expect(calls, 0);

    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, 1);

    // Still pressed: the action does not repeat.
    await tester.pump(const Duration(milliseconds: 2000));
    expect(calls, 1);

    await gesture.up();
    await tester.pump();
    expect(calls, 1);
  });

  testWidgets('does not fire when released early', (tester) async {
    setViewport(tester, const Size(480, 320));
    var calls = 0;
    await tester.pumpWidget(
      _wrap(DdHoldButton(label: 'Hold', onHold: () => calls++)),
    );

    final gesture = await _press(tester);
    await tester.pump(const Duration(milliseconds: 1000));
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3000));

    expect(calls, 0);
  });

  testWidgets('fires again on a second full hold', (tester) async {
    setViewport(tester, const Size(480, 320));
    var calls = 0;
    await tester.pumpWidget(
      _wrap(DdHoldButton(label: 'Hold', onHold: () => calls++)),
    );

    await _hold(tester, const Duration(milliseconds: 1500));
    expect(calls, 1);

    await _hold(tester, const Duration(milliseconds: 1500));
    expect(calls, 2);
  });

  testWidgets('cancels when the pointer is cancelled', (tester) async {
    setViewport(tester, const Size(480, 320));
    var calls = 0;
    await tester.pumpWidget(
      _wrap(DdHoldButton(label: 'Hold', onHold: () => calls++)),
    );

    final gesture = await _press(tester);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));

    expect(calls, 0);
    expect(_progress(tester), 0);
  });

  testWidgets('cancels when dragged out', (tester) async {
    setViewport(tester, const Size(480, 320));
    var calls = 0;
    await tester.pumpWidget(
      _wrap(DdHoldButton(label: 'Hold', onHold: () => calls++)),
    );

    final gesture = await _press(tester);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveBy(const Offset(0, 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2000));
    expect(calls, 0);

    await gesture.up();
    await tester.pump();
    expect(calls, 0);
  });

  testWidgets('shows progress while holding', (tester) async {
    setViewport(tester, const Size(480, 320));
    await tester.pumpWidget(_wrap(DdHoldButton(label: 'Hold', onHold: () {})));

    final gesture = await _press(tester);
    expect(_progress(tester), 0);

    await tester.pump(const Duration(milliseconds: 750));
    expect(_progress(tester), greaterThan(0.4));
    expect(_progress(tester), lessThan(0.6));

    await gesture.up();
    await tester.pump();
    expect(_progress(tester), 0);
  });

  testWidgets('does not react when disabled', (tester) async {
    setViewport(tester, const Size(480, 320));
    var calls = 0;
    await tester.pumpWidget(
      _wrap(DdHoldButton(label: 'Hold', enabled: false, onHold: () => calls++)),
    );

    final gesture = await _press(tester);
    await tester.pump(const Duration(milliseconds: 3000));
    await gesture.up();
    await tester.pump();
    expect(calls, 0);

    expect(
      _material(tester).color,
      AppColors.surfaceAlt.withValues(alpha: 0.4),
    );

    final detector = tester.widget<Listener>(
      find
          .descendant(
            of: find.byType(DdHoldButton),
            matching: find.byType(Listener),
          )
          .first,
    );
    expect(detector.onPointerDown, isNull);
    expect(_semantics(tester).properties.enabled, isFalse);
  });

  testWidgets('exposes holdKey', (tester) async {
    setViewport(tester, const Size(480, 320));
    var calls = 0;
    const holdKey = Key('hold-start');
    await tester.pumpWidget(
      _wrap(
        DdHoldButton(label: 'Hold', holdKey: holdKey, onHold: () => calls++),
      ),
    );

    expect(find.byKey(holdKey), findsOneWidget);

    final gesture = await _press(tester, key: holdKey);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(calls, 1);

    await gesture.up();
    await tester.pump();
  });

  testWidgets('dispose during hold does not throw', (tester) async {
    setViewport(tester, const Size(480, 320));
    await tester.pumpWidget(_wrap(DdHoldButton(label: 'Hold', onHold: () {})));

    final gesture = await _press(tester);
    await tester.pump(const Duration(milliseconds: 500));

    await tester.pumpWidget(_wrap(const SizedBox.shrink()));
    await tester.pump(const Duration(milliseconds: 2000));
    expect(tester.takeException(), isNull);

    await gesture.up();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('honours a custom hold duration', (tester) async {
    setViewport(tester, const Size(480, 320));
    var calls = 0;
    await tester.pumpWidget(
      _wrap(
        DdHoldButton(
          label: 'Hold',
          holdDuration: const Duration(milliseconds: 500),
          onHold: () => calls++,
        ),
      ),
    );

    final gesture = await _press(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls, 0);

    await tester.pump(const Duration(milliseconds: 200));
    expect(calls, 1);

    await gesture.up();
    await tester.pump();
  });

  testWidgets('reacts to duration and enabled updates', (tester) async {
    setViewport(tester, const Size(480, 320));
    var calls = 0;

    Widget build({required Duration duration, required bool enabled}) {
      return _wrap(
        DdHoldButton(
          label: 'Hold',
          holdDuration: duration,
          enabled: enabled,
          onHold: () => calls++,
        ),
      );
    }

    await tester.pumpWidget(
      build(duration: const Duration(milliseconds: 1500), enabled: true),
    );
    final gesture = await _press(tester);
    await tester.pump(const Duration(milliseconds: 500));

    // Disabling the button mid-hold cancels the pending action.
    await tester.pumpWidget(
      build(duration: const Duration(milliseconds: 1500), enabled: false),
    );
    await tester.pump(const Duration(milliseconds: 2000));
    expect(calls, 0);

    await gesture.up();
    await tester.pump();

    // The updated duration applies to the next press.
    await tester.pumpWidget(
      build(duration: const Duration(milliseconds: 400), enabled: true),
    );
    final again = await _press(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls, 1);

    await again.up();
    await tester.pump();
  });

  testWidgets('renders the danger palette', (tester) async {
    setViewport(tester, const Size(480, 320));
    await tester.pumpWidget(
      _wrap(DdHoldButton(label: 'Hold', danger: true, onHold: () {})),
    );

    expect(_material(tester).color, AppColors.danger);
    expect(find.text('Hold'), findsOneWidget);
  });
}
