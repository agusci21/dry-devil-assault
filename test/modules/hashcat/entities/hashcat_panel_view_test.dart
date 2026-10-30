import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_panel_view.dart';

void main() {
  test('every panel view exposes its appbar label', () {
    expect(HashcatPanelView.wizard.label, 'Asistente');
    expect(HashcatPanelView.hashes.label, 'Hashes');
    expect(HashcatPanelView.jobs.label, 'Jobs');
    expect(HashcatPanelView.values, [
      HashcatPanelView.wizard,
      HashcatPanelView.hashes,
      HashcatPanelView.jobs,
    ]);
  });
}
