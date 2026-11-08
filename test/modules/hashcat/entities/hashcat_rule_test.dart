import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_rule.dart';

void main() {
  test('el catálogo expone cinco reglas con metadatos completos', () {
    expect(HashcatRuleCatalog.all, hasLength(5));
    expect(
      HashcatRuleCatalog.all.map((rule) => rule.id).toSet(),
      hasLength(HashcatRuleCatalog.all.length),
    );

    for (final rule in HashcatRuleCatalog.all) {
      expect(rule.id, isNotEmpty);
      expect(rule.fileName, endsWith('.rule'));
      expect(rule.label, isNotEmpty);
      expect(rule.description, isNotEmpty);
    }
  });

  test('los ids del catálogo son los documentados', () {
    expect(HashcatRuleCatalog.all.map((rule) => rule.id).toList(), [
      'basic',
      'years',
      'ssidSuffix',
      'leet',
      'combo',
    ]);
  });

  test('cada archivo de regla existe en assets/hashcat/rules', () {
    for (final rule in HashcatRuleCatalog.all) {
      final file = File('assets/hashcat/rules/${rule.fileName}');
      expect(file.existsSync(), isTrue, reason: 'Falta ${file.path}');
    }
  });

  test('byId resuelve reglas conocidas y devuelve null para desconocidas', () {
    expect(HashcatRuleCatalog.byId('basic'), HashcatRuleCatalog.basic);
    expect(HashcatRuleCatalog.byId('years'), HashcatRuleCatalog.years);
    expect(
      HashcatRuleCatalog.byId('ssidSuffix'),
      HashcatRuleCatalog.ssidSuffix,
    );
    expect(HashcatRuleCatalog.byId('leet'), HashcatRuleCatalog.leet);
    expect(HashcatRuleCatalog.byId('combo'), HashcatRuleCatalog.combo);

    expect(HashcatRuleCatalog.byId('missing'), isNull);
    expect(HashcatRuleCatalog.byId(''), isNull);
    expect(HashcatRuleCatalog.byId('Basic'), isNull);
  });

  test('el fallback es la regla básica', () {
    expect(HashcatRuleCatalog.fallback, HashcatRuleCatalog.basic);
    expect(HashcatRuleCatalog.fallback.id, 'basic');
  });

  test('las reglas comparan por valor', () {
    const copy = HashcatRule(
      id: 'basic',
      fileName: 'dd_basic.rule',
      label: 'Básicas',
      description: 'Sufijos, prefijos, mayúsculas y sustituciones frecuentes.',
    );

    expect(HashcatRuleCatalog.basic, copy);
    expect(HashcatRuleCatalog.basic.hashCode, copy.hashCode);
    expect(HashcatRuleCatalog.basic, isNot(HashcatRuleCatalog.years));
  });
}
