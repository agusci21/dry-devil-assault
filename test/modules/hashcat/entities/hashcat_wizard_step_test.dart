import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';

void main() {
  test('los pasos siguen el orden del asistente', () {
    expect(HashcatWizardStep.values, [
      HashcatWizardStep.hashSource,
      HashcatWizardStep.profile,
      HashcatWizardStep.dictionary,
      HashcatWizardStep.rules,
      HashcatWizardStep.device,
      HashcatWizardStep.advanced,
      HashcatWizardStep.review,
    ]);
  });

  test('next avanza y devuelve null en el último paso', () {
    expect(HashcatWizardStep.hashSource.next, HashcatWizardStep.profile);
    expect(HashcatWizardStep.profile.next, HashcatWizardStep.dictionary);
    expect(HashcatWizardStep.dictionary.next, HashcatWizardStep.rules);
    expect(HashcatWizardStep.rules.next, HashcatWizardStep.device);
    expect(HashcatWizardStep.device.next, HashcatWizardStep.advanced);
    expect(HashcatWizardStep.advanced.next, HashcatWizardStep.review);
    expect(HashcatWizardStep.review.next, isNull);
  });

  test('previous retrocede y devuelve null en el primer paso', () {
    expect(HashcatWizardStep.hashSource.previous, isNull);
    expect(HashcatWizardStep.profile.previous, HashcatWizardStep.hashSource);
    expect(HashcatWizardStep.dictionary.previous, HashcatWizardStep.profile);
    expect(HashcatWizardStep.rules.previous, HashcatWizardStep.dictionary);
    expect(HashcatWizardStep.device.previous, HashcatWizardStep.rules);
    expect(HashcatWizardStep.advanced.previous, HashcatWizardStep.device);
    expect(HashcatWizardStep.review.previous, HashcatWizardStep.advanced);
  });

  test('todos los pasos tienen una etiqueta visible', () {
    for (final step in HashcatWizardStep.values) {
      expect(step.label, isNotEmpty);
    }
  });
}
