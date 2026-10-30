import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/hashcat_console.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';

import '../../../../test_helpers.dart';

HashcatConsoleLine _line(String text, {bool isError = false}) {
  return HashcatConsoleLine(text: text, isError: isError);
}

Widget _host(
  List<HashcatConsoleLine> lines, {
  bool truncated = false,
  ScrollController? controller,
}) {
  return wrap(
    SizedBox(
      height: 360,
      child: HashcatConsole(
        lines: lines,
        truncated: truncated,
        controller: controller,
      ),
    ),
  );
}

DdButton _toEnd(WidgetTester tester) {
  return tester.widget<DdButton>(
    find.byKey(const ValueKey<String>('console-to-end')),
  );
}

void main() {
  testWidgets('shows an empty state without lines', (tester) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host(const []));

    expect(find.text('Sin actividad todavía.'), findsOneWidget);
    expect(_toEnd(tester).onPressed, isNull);
  });

  testWidgets('renders every non-empty line', (tester) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(
      _host([_line('Iniciando'), _line('Cargando diccionario')]),
    );

    expect(find.text('Iniciando'), findsOneWidget);
    expect(find.text('Cargando diccionario'), findsOneWidget);
    expect(find.text('Sin actividad todavía.'), findsNothing);
    expect(_toEnd(tester).onPressed, isNotNull);
  });

  testWidgets('prefixes and colours stderr lines', (tester) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host([_line('falló', isError: true)]));

    final text = tester.widget<DdText>(
      find.widgetWithText(DdText, 'stderr: falló'),
    );
    expect(text.color, AppColors.danger);
  });

  testWidgets('ignores blank lines', (tester) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host([_line('   '), _line('ok')]));

    expect(find.text('ok'), findsOneWidget);
    expect(find.text(''), findsNothing);
    expect(find.text('Sin actividad todavía.'), findsNothing);
  });

  testWidgets('treats a list made only of blank lines as empty', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host([_line(''), _line('\r')]));

    expect(find.text('Sin actividad todavía.'), findsOneWidget);
  });

  testWidgets('warns when the ring buffer dropped old lines', (tester) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(_host([_line('última')], truncated: true));

    expect(
      find.text('Consola truncada: se descartaron líneas anteriores.'),
      findsOneWidget,
    );
  });

  testWidgets('strips ANSI sequences instead of rendering them', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    await tester.pumpWidget(
      _host([_line('\x1B[31mrojo\x1B[0m y \x1B[1mnegrita\x1B[0m')]),
    );

    expect(find.text('rojo y negrita'), findsOneWidget);
    expect(find.textContaining('\x1B'), findsNothing);
  });

  testWidgets('go to end button is enabled and scrolls the log', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final controller = ScrollController();
    await tester.pumpWidget(
      _host([
        for (var index = 0; index < 40; index++) _line('línea $index'),
      ], controller: controller),
    );
    await tester.pumpAndSettle();

    expect(controller.hasClients, isTrue);
    controller.jumpTo(0);
    await tester.pump();
    expect(controller.offset, lessThan(controller.position.maxScrollExtent));

    await tester.tap(find.byKey(const ValueKey<String>('console-to-end')));
    await tester.pumpAndSettle();

    expect(controller.offset, controller.position.maxScrollExtent);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('follows new lines automatically', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final controller = ScrollController();
    await tester.pumpWidget(
      _host([
        for (var index = 0; index < 5; index++) _line('inicio $index'),
      ], controller: controller),
    );
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      _host([
        for (var index = 0; index < 5; index++) _line('inicio $index'),
        for (var index = 0; index < 40; index++) _line('nueva $index'),
      ], controller: controller),
    );
    await tester.pumpAndSettle();

    expect(controller.offset, controller.position.maxScrollExtent);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
