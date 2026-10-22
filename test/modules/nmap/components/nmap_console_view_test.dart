import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_console_view.dart';

import '../../../test_helpers.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: SizedBox(
        width: 480,
        height: 320,
        child: Padding(
          padding: const EdgeInsets.all(DdSpacing.sm),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('renders the empty console and appends lines', (tester) async {
    setViewport(tester, const Size(480, 320));
    final lines = <NmapConsoleLine>[];

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) =>
            _wrap(NmapConsoleView(lines: lines, truncated: false)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Esperando salida de nmap…'), findsOneWidget);
    expect(find.text('0 líneas'), findsOneWidget);

    lines.add(const NmapConsoleLine('Starting Nmap'));
    lines.add(const NmapConsoleLine('error', isError: true));
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) =>
            _wrap(NmapConsoleView(lines: lines, truncated: false)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Starting Nmap'), findsOneWidget);
    expect(find.text('error'), findsOneWidget);
    expect(find.text('2 líneas'), findsOneWidget);
  });

  testWidgets('shows the truncation notice', (tester) async {
    setViewport(tester, const Size(480, 320));
    await tester.pumpWidget(
      _wrap(
        const NmapConsoleView(
          lines: [NmapConsoleLine('line')],
          truncated: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Salida recortada para ahorrar memoria.'), findsOneWidget);
  });

  testWidgets('pauses auto-follow when scrolling up and resumes', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final lines = [
      for (var index = 0; index < 40; index++) NmapConsoleLine('line $index'),
    ];

    await tester.pumpWidget(
      _wrap(const NmapConsoleView(lines: [], truncated: false)),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _wrap(NmapConsoleView(lines: lines, truncated: false)),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.vertical_align_bottom), findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pause), findsOneWidget);

    await tester.tap(find.byIcon(Icons.pause));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.vertical_align_bottom), findsOneWidget);
  });
}
