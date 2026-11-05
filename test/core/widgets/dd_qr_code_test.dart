import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_qr_code.dart';

import '../../test_helpers.dart';

void main() {
  group('DdQrCode', () {
    testWidgets('renders a QR image with the default size and data', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(const DdQrCode(data: 'WIFI:T:WPA;S:dry-devil;P:secret;;')),
      );

      expect(find.byType(QrImageView), findsOneWidget);
      final qr = tester.widget<QrImageView>(find.byType(QrImageView));
      expect(qr.size, 180);
      expect(qr.errorCorrectionLevel, QrErrorCorrectLevel.M);
      expect(qr.semanticsLabel, 'Código QR');
      expect(tester.takeException(), isNull);
    });

    testWidgets('honours size, colours and semantic label', (tester) async {
      await tester.pumpWidget(
        wrap(
          const DdQrCode(
            data: 'drydevil://pair?v=1',
            size: 120,
            backgroundColor: Colors.white,
            foregroundColor: Colors.black,
            semanticLabel: 'QR de emparejamiento',
          ),
        ),
      );

      final qr = tester.widget<QrImageView>(find.byType(QrImageView));
      expect(qr.size, 120);
      expect(qr.backgroundColor, Colors.white);
      expect(qr.eyeStyle.color, Colors.black);
      expect(qr.dataModuleStyle.color, Colors.black);
      expect(qr.semanticsLabel, 'QR de emparejamiento');
      expect(qr.eyeStyle.eyeShape, QrEyeShape.square);
      expect(qr.dataModuleStyle.dataModuleShape, QrDataModuleShape.square);
    });

    testWidgets('uses the theme background as the default foreground', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(const DdQrCode(data: 'x')));

      final qr = tester.widget<QrImageView>(find.byType(QrImageView));
      expect(qr.eyeStyle.color, AppColors.background);
      expect(qr.dataModuleStyle.color, AppColors.background);
    });
  });
}
