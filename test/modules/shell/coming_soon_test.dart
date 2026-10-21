import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/shell/components/coming_soon/coming_soon.dart';

import '../../test_helpers.dart';

void main() {
  testWidgets('renders the feature label and coming-soon status', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const ComingSoon(featureLabel: 'Escaneo de redes')),
    );

    expect(find.text('Escaneo de redes'), findsOneWidget);
    expect(find.text('Próximamente'), findsOneWidget);
    expect(find.text('Este módulo aún no está implementado.'), findsOneWidget);
  });
}
