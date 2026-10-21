import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_choice_list.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_command_preview.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_multi_choice.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_toggle_button.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

import '../../../test_helpers.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

NmapCommand _allTokenKindsCommand() {
  return const NmapCommand(
    executable: 'sudo',
    arguments: ['-n', 'nmap', '-sS', '--script=vuln', '192.168.1.1'],
    tokens: [
      NmapCommandToken(text: 'sudo', kind: NmapTokenKind.sudo),
      NmapCommandToken(text: '-n', kind: NmapTokenKind.option),
      NmapCommandToken(text: 'nmap', kind: NmapTokenKind.executable),
      NmapCommandToken(
        text: '-sS',
        kind: NmapTokenKind.option,
        step: NmapStep.scan,
      ),
      NmapCommandToken(
        text: '--script=vuln',
        kind: NmapTokenKind.script,
        step: NmapStep.detection,
      ),
      NmapCommandToken(
        text: '192.168.1.1',
        kind: NmapTokenKind.target,
        step: NmapStep.target,
      ),
      NmapCommandToken(text: 'value', kind: NmapTokenKind.value),
    ],
    segments: [
      NmapCommandSegment(title: 'sudo -n', description: 'Eleva privilegios.'),
      NmapCommandSegment(
        title: '-sS',
        description: 'TCP SYN.',
        step: NmapStep.scan,
      ),
    ],
    summary: 'Resumen.',
    isSudo: true,
    targets: ['192.168.1.1'],
  );
}

void main() {
  testWidgets('NmapChoiceList selects an option', (tester) async {
    var selected = 1;
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => NmapChoiceList<int>(
            value: selected,
            choices: const [
              NmapChoice(value: 1, label: 'One'),
              NmapChoice(value: 2, label: 'Two'),
            ],
            onChanged: (value) => setState(() => selected = value),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(selected, 2);
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
  });

  testWidgets('NmapMultiChoice toggles values', (tester) async {
    final values = <int>{1};
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => NmapMultiChoice<int>(
            values: values,
            choices: const [
              NmapChoice(value: 1, label: 'One'),
              NmapChoice(value: 2, label: 'Two'),
            ],
            onToggle: (value, selected) {
              setState(() {
                if (selected) {
                  values.add(value);
                } else {
                  values.remove(value);
                }
              });
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(values, {1, 2});
    await tester.tap(find.text('One'));
    await tester.pumpAndSettle();
    expect(values, {2});
  });

  testWidgets('NmapMultiChoice uses one column when narrow', (tester) async {
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 200,
          child: NmapMultiChoice<int>(
            values: const {1},
            choices: const [NmapChoice(value: 1, label: 'One')],
            onToggle: (_, _) {},
          ),
        ),
      ),
    );
    expect(find.text('One'), findsOneWidget);
  });

  testWidgets('NmapToggleButton toggles', (tester) async {
    var selected = false;
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => NmapToggleButton(
            label: 'Option',
            selected: selected,
            onPressed: () => setState(() => selected = !selected),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Option'));
    await tester.pumpAndSettle();
    expect(selected, isTrue);
  });

  testWidgets('command preview highlights tokens and jumps to steps', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 800));
    NmapStep? tapped;
    await tester.pumpWidget(
      _wrap(
        NmapCommandPreview(
          command: _allTokenKindsCommand(),
          onStepTap: (step) => tapped = step,
        ),
      ),
    );

    expect(
      find.text('Toca una opción resaltada para editar su paso.'),
      findsOneWidget,
    );
    expect(find.text('sudo'), findsOneWidget);
    expect(find.text('value'), findsOneWidget);

    await tester.tap(find.text('--script=vuln'));
    expect(tapped, NmapStep.detection);
    await tester.tap(find.text('192.168.1.1'));
    expect(tapped, NmapStep.target);
  });

  testWidgets('non-interactive preview does not show the hint', (tester) async {
    await tester.pumpWidget(
      _wrap(
        NmapCommandPreview(
          command: _allTokenKindsCommand(),
          interactive: false,
        ),
      ),
    );
    expect(
      find.text('Toca una opción resaltada para editar su paso.'),
      findsNothing,
    );
    await tester.tap(find.text('--script=vuln'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('explanation rows jump to their step', (tester) async {
    setViewport(tester, const Size(480, 800));
    NmapStep? tapped;
    await tester.pumpWidget(
      _wrap(
        NmapCommandExplanation(
          command: _allTokenKindsCommand(),
          onStepTap: (step) => tapped = step,
        ),
      ),
    );

    await tester.tap(find.text('-sS'));
    expect(tapped, NmapStep.scan);
    expect(find.text('Editar: Escaneo'), findsOneWidget);
    await tester.tap(find.text('sudo -n'));
    expect(tapped, NmapStep.scan);
  });
}
