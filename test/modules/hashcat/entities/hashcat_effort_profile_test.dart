import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';

void main() {
  test('cada perfil mapea workload, kernel optimizado y reglas', () {
    expect(HashcatEffortProfile.light.workloadProfile, 1);
    expect(HashcatEffortProfile.light.optimizedKernel, isTrue);
    expect(HashcatEffortProfile.light.ruleIds, ['basic']);

    expect(HashcatEffortProfile.balanced.workloadProfile, 2);
    expect(HashcatEffortProfile.balanced.optimizedKernel, isTrue);
    expect(HashcatEffortProfile.balanced.ruleIds, ['basic']);

    expect(HashcatEffortProfile.intense.workloadProfile, 3);
    expect(HashcatEffortProfile.intense.optimizedKernel, isFalse);
    expect(HashcatEffortProfile.intense.ruleIds, ['basic', 'years']);

    expect(HashcatEffortProfile.maximum.workloadProfile, 4);
    expect(HashcatEffortProfile.maximum.optimizedKernel, isFalse);
    expect(HashcatEffortProfile.maximum.ruleIds, ['combo']);
  });

  test('todos los perfiles refrescan el estado cada dos segundos', () {
    for (final profile in HashcatEffortProfile.values) {
      expect(profile.statusTimerSeconds, 2);
    }
  });

  test('fromId resuelve ids válidos y tolera mayúsculas y espacios', () {
    for (final profile in HashcatEffortProfile.values) {
      expect(HashcatEffortProfile.fromId(profile.id), profile);
    }

    expect(
      HashcatEffortProfile.fromId('  LIGHT '),
      HashcatEffortProfile.light,
    );
    expect(
      HashcatEffortProfile.fromId('Maximum'),
      HashcatEffortProfile.maximum,
    );
  });

  test('fromId cae en equilibrado para valores desconocidos o vacíos', () {
    expect(
      HashcatEffortProfile.fromId('unknown'),
      HashcatEffortProfile.balanced,
    );
    expect(HashcatEffortProfile.fromId(''), HashcatEffortProfile.balanced);
    expect(HashcatEffortProfile.fromId('   '), HashcatEffortProfile.balanced);
    expect(HashcatEffortProfile.fromId(null), HashcatEffortProfile.balanced);
  });

  test('ids y labels son únicos y no vacíos', () {
    final ids = HashcatEffortProfile.values.map((profile) => profile.id);
    final labels = HashcatEffortProfile.values.map(
      (profile) => profile.label,
    );

    expect(ids.toSet(), hasLength(HashcatEffortProfile.values.length));
    expect(labels.toSet(), hasLength(HashcatEffortProfile.values.length));

    for (final profile in HashcatEffortProfile.values) {
      expect(profile.id, isNotEmpty);
      expect(profile.label, isNotEmpty);
      expect(profile.description, isNotEmpty);
    }
  });
}
