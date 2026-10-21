import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:dry_devil/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('arranca, muestra el navbar y navega', (tester) async {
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

    // La segunda página del panel es accesible con el botón inferior.
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    expect(find.text('Captura de handshakes'), findsOneWidget);
    expect(find.text('Ajustes'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();

    // Navega a una feature aún no implementada.
    await tester.tap(find.text('Vulnerabilidades'));
    await tester.pumpAndSettle();
    expect(find.text('Próximamente'), findsOneWidget);
  });
}
