import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/shell/entities/feature_option.dart';

void main() {
  test('FeatureOption lists every potential option', () {
    expect(FeatureOption.values.length, 10);
  });

  test('FeatureOption exposes the expected labels', () {
    expect(FeatureOption.home.label, 'Inicio');
    expect(FeatureOption.networkScan.label, 'Escaneo de redes');
    expect(FeatureOption.history.label, 'Historial');
    expect(FeatureOption.vulnerabilityScan.label, 'Vulnerabilidades');
    expect(FeatureOption.handshakeCapture.label, 'Captura de handshakes');
    expect(FeatureOption.hashcat.label, 'Hashcat');
    expect(FeatureOption.bettercap.label, 'Bettercap');
    expect(FeatureOption.wifiHotspot.label, 'Red WiFi propia');
    expect(FeatureOption.settings.label, 'Ajustes');
  });

  test('every option has an icon', () {
    for (final option in FeatureOption.values) {
      expect(option.icon, isNotNull);
    }
  });
}
