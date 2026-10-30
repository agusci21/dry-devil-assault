import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/temperature_indicator.dart';

import '../../../../test_helpers.dart';

Widget _host({
  int? currentC,
  int thresholdC = 80,
  bool autoPauseEnabled = true,
  bool pausedThermal = false,
}) {
  return wrap(
    Center(
      child: TemperatureIndicator(
        currentC: currentC,
        thresholdC: thresholdC,
        autoPauseEnabled: autoPauseEnabled,
        pausedThermal: pausedThermal,
      ),
    ),
  );
}

DdStatusIndicator _indicator(WidgetTester tester) {
  return tester.widget<DdStatusIndicator>(find.byType(DdStatusIndicator));
}

DdText _level(WidgetTester tester) {
  return tester.widget<DdText>(
    find.byKey(const ValueKey<String>('temperature-level')),
  );
}

void main() {
  testWidgets('shows a dash when there is no sensor reading', (tester) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host(currentC: null));

    expect(find.text('Temperatura: —'), findsOneWidget);
    expect(_level(tester).text, 'Sin lectura');
    expect(_indicator(tester).color, AppColors.textSecondary);
  });

  testWidgets('renders a normal reading and the pause threshold', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host(currentC: 68));

    expect(find.text('Temperatura: 68 °C'), findsOneWidget);
    expect(_level(tester).text, 'Normal');
    expect(_indicator(tester).color, AppColors.primary);
    expect(find.text('Pausa automática a 80 °C'), findsOneWidget);
  });

  testWidgets('warns at 75 °C without reaching the threshold', (tester) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host(currentC: 75));

    expect(_level(tester).text, 'Aviso');
    expect(_indicator(tester).color, AppColors.warning);
  });

  testWidgets('marks the reading critical at the threshold', (tester) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host(currentC: 80));

    expect(_level(tester).text, 'Crítico');
    expect(_indicator(tester).color, AppColors.danger);
  });

  testWidgets('explains that auto-pause is off', (tester) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host(currentC: 68, autoPauseEnabled: false));

    expect(
      find.text('Pausa automática desactivada · no se pausará por temperatura'),
      findsOneWidget,
    );
    expect(find.textContaining('Pausa automática a '), findsNothing);
  });

  testWidgets('shows the protection banner while paused by temperature', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host(currentC: 82, pausedThermal: true));

    expect(find.text('Pausado para proteger el equipo'), findsOneWidget);
    expect(_level(tester).text, 'Crítico');
  });

  testWidgets('keeps the threshold visible on the compact LCD', (tester) async {
    setViewport(tester, const Size(320, 480));
    await tester.pumpWidget(_host(currentC: 76));

    expect(find.text('Temperatura: 76 °C'), findsOneWidget);
    expect(_level(tester).text, 'Aviso');
    expect(find.text('Pausa automática a 80 °C'), findsOneWidget);
  });
}
