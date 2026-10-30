import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_thermal_policy.dart';

void main() {
  test('los valores por defecto son aviso 75, pausa 80 y auto-pausa off', () {
    const policy = HashcatThermalPolicy();
    expect(policy.warnCelsius, 75);
    expect(policy.pauseCelsius, 80);
    expect(policy.autoPauseEnabled, isFalse);
    expect(policy.effectivePauseCelsius, 80);
  });

  test('levelFor clasifica null, normal, aviso y crítico', () {
    const policy = HashcatThermalPolicy();
    expect(policy.levelFor(null), HashcatThermalLevel.normal);
    expect(policy.levelFor(40), HashcatThermalLevel.normal);
    expect(policy.levelFor(74.9), HashcatThermalLevel.normal);
    expect(policy.levelFor(75), HashcatThermalLevel.warning);
    expect(policy.levelFor(79.9), HashcatThermalLevel.warning);
    expect(policy.levelFor(80), HashcatThermalLevel.critical);
    expect(policy.levelFor(120), HashcatThermalLevel.critical);
  });

  test('shouldPause respeta la habilitación y el umbral', () {
    const off = HashcatThermalPolicy();
    expect(off.shouldPause(90), isFalse);
    expect(off.shouldPause(null), isFalse);

    const on = HashcatThermalPolicy(autoPauseEnabled: true);
    expect(on.shouldPause(null), isFalse);
    expect(on.shouldPause(79.9), isFalse);
    expect(on.shouldPause(80), isTrue);
    expect(on.shouldPause(95), isTrue);
  });

  test('normaliza umbrales invertidos', () {
    const policy = HashcatThermalPolicy(warnCelsius: 75, pauseCelsius: 70);
    expect(policy.effectivePauseCelsius, 76);
    expect(policy.levelFor(75.5), HashcatThermalLevel.warning);
    expect(policy.levelFor(76), HashcatThermalLevel.critical);

    const equal = HashcatThermalPolicy(warnCelsius: 60, pauseCelsius: 60);
    expect(equal.effectivePauseCelsius, 61);
  });

  test('describe devuelve texto corto para cada nivel', () {
    const policy = HashcatThermalPolicy();
    expect(policy.describe(null), 'Temperatura no disponible');
    expect(policy.describe(50), 'Temperatura normal: 50.0 °C');
    expect(policy.describe(76), 'Temperatura alta: 76.0 °C');
    expect(policy.describe(85), 'Temperatura crítica: 85.0 °C');
  });

  test('es value-equal', () {
    const a = HashcatThermalPolicy();
    const b = HashcatThermalPolicy();
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(const HashcatThermalPolicy(warnCelsius: 70)));
  });
}
