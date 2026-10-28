import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_result_screen.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_stats.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_metrics.dart';

import '../../../test_helpers.dart';

const network = HandshakeNetwork(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  eapolCount: 2,
  pmkidCount: 1,
);

Widget result({
  HandshakeConversion? conversion,
  HandshakeStats stats = const HandshakeStats(eapol: 2, pmkid: 1),
  String? hashPath = '/tmp/a.hc22000',
  String? conversionError,
  String? capturePath,
  String? warning,
  bool saved = true,
  VoidCallback? onBack,
  VoidCallback? onNew,
  VoidCallback? onEdit,
}) {
  return wrap(
    SizedBox(
      height: 600,
      child: HandshakeResultScreen(
        title: 'MiRed',
        subtitle: 'Completada · 1m · aa:bb:cc:dd:ee:ff',
        stats: stats,
        conversion: conversion,
        hashPath: hashPath,
        conversionError: conversionError,
        capturePath: capturePath,
        saved: saved,
        warning: warning,
        onBack: onBack,
        onNew: onNew,
        onEdit: onEdit,
      ),
    ),
  );
}

void main() {
  testWidgets('shows captured networks, hash file and actions', (tester) async {
    var back = 0;
    var newCapture = 0;
    var edit = 0;
    await tester.pumpWidget(
      result(
        conversion: const HandshakeConversion(
          hashCount: 3,
          eapolCount: 2,
          pmkidCount: 1,
          essidCount: 1,
          networks: [network],
        ),
        conversionError: 'aviso',
        warning: 'historial',
        onBack: () => back++,
        onNew: () => newCapture++,
        onEdit: () => edit++,
      ),
    );
    expect(find.text('3 hashes · 1 ESSID'), findsOneWidget);
    expect(find.text('MiRed'), findsWidgets);
    expect(find.text('2 EAPOL · 1 PMKID'), findsOneWidget);
    expect(find.text('/tmp/a.hc22000'), findsOneWidget);
    expect(find.text('aviso'), findsOneWidget);
    expect(find.text('historial'), findsOneWidget);
    expect(find.text('Guardado en el historial.'), findsOneWidget);

    await tester.ensureVisible(find.text('Nueva captura'));
    await tester.pump();
    await tester.tap(find.text('Nueva captura'));
    await tester.ensureVisible(find.text('Editar y repetir'));
    await tester.pump();
    await tester.tap(find.text('Editar y repetir'));
    await tester.tap(find.byIcon(Icons.chevron_left));
    expect(newCapture, 1);
    expect(edit, 1);
    expect(back, 1);
  });

  testWidgets('shows the preserved .cap when conversion is unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(
      result(
        conversion: const HandshakeConversion.empty(
          capturePath: '/tmp/capture-01.cap',
        ),
        hashPath: null,
        capturePath: '/tmp/capture-01.cap',
      ),
    );
    expect(find.text('Captura guardada (.cap)'), findsOneWidget);
    expect(find.text('/tmp/capture-01.cap'), findsOneWidget);
  });

  testWidgets('explains missing hashes with and without EAPOL', (tester) async {
    await tester.pumpWidget(
      result(conversion: null, saved: false, stats: const HandshakeStats()),
    );
    expect(find.text('Sin hashes capturados'), findsOneWidget);
    expect(
      find.textContaining('No se capturó ningún handshake'),
      findsOneWidget,
    );
    expect(find.text('Guardado en el historial.'), findsNothing);

    await tester.pumpWidget(
      result(
        conversion: const HandshakeConversion.empty(),
        stats: const HandshakeStats(eapol: 1),
      ),
    );
    expect(find.textContaining('Se vieron mensajes EAPOL'), findsOneWidget);
  });

  testWidgets('metrics render all counters', (tester) async {
    await tester.pumpWidget(
      wrap(
        const HandshakeMetrics(
          stats: HandshakeStats(
            accessPoints: 2,
            clients: 3,
            eapol: 4,
            pmkid: 5,
          ),
        ),
      ),
    );
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  });
}
