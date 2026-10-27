import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:dry_devil/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('arranca, muestra el navbar y navega', (tester) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await app.main();
    await tester.pumpAndSettle();

    // El navbar lista las features (en 480x320 se pagina con las flechas).
    expect(find.text('Inicio'), findsWidgets);
    expect(find.text('Escaneo de redes'), findsOneWidget);
    expect(find.text('Vulnerabilidades'), findsOneWidget);

    // El home renderiza la información del sistema (en compacto el label
    // lleva ":" porque la fila es inline).
    expect(find.textContaining('Sistema operativo'), findsOneWidget);
    expect(find.textContaining('Kernel'), findsOneWidget);
    expect(find.text('Software requerido'), findsOneWidget);

    // La segunda página del panel es accesible con el botón inferior.
    await tester.tap(
      find.byKey(const ValueKey<String>('feature-panel-page-down')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Captura de handshakes'), findsOneWidget);
    expect(find.text('Ajustes'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('feature-panel-page-up')),
    );
    await tester.pumpAndSettle();

    // Navega a una feature aún no implementada.
    await tester.tap(find.text('Vulnerabilidades'));
    await tester.pumpAndSettle();
    expect(find.text('Próximamente'), findsOneWidget);

    // Abre Nmap desde el navbar y comprueba el asistente sin ejecutar nada.
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escaneo de redes'));
    await tester.pumpAndSettle();
    expect(find.text('Escaneo de redes'), findsOneWidget);
    expect(find.textContaining('Paso 1/5'), findsOneWidget);

    // Ajusta el último octeto con el selector estructurado. El objetivo por
    // defecto es la subred local terminada en `.0/24`.
    final octetUp = find.byKey(const ValueKey<String>('nmap-octet-4-up'));
    await tester.ensureVisible(octetUp);
    await tester.pumpAndSettle();
    await tester.tap(octetUp);
    await tester.pumpAndSettle();
    expect(find.textContaining('/24'), findsWidgets);
    expect(find.textContaining('.1/24'), findsWidgets);

    for (var step = 0; step < 4; step++) {
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
    }
    expect(find.text('Comando a ejecutar'), findsOneWidget);
    expect(find.textContaining('.1/24'), findsWidgets);
    expect(find.text('Ejecutar escaneo'), findsOneWidget);

    // Abre el asistente de handshakes sin lanzar herramientas nativas.
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    if (find.text('Captura de handshakes').evaluate().isEmpty) {
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Captura de handshakes'));
    await tester.pumpAndSettle();
    expect(find.text('Captura de handshakes'), findsOneWidget);
    expect(find.textContaining('Paso 1/4'), findsOneWidget);
    expect(find.text('Adaptador WiFi'), findsOneWidget);
  });
}
