import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_ssid_candidates.dart';

void main() {
  test('ignora SSID vacíos o solo espacios', () {
    expect(HashcatSsidCandidates.generate(const []), isEmpty);
    expect(HashcatSsidCandidates.generate(['', '   ', '\n\t']), isEmpty);
  });

  test('genera variantes de caja y sufijos', () {
    final candidates = HashcatSsidCandidates.generate(['Home']);
    expect(candidates.first, 'Home');
    expect(candidates, containsAll(['Home', 'home', 'HOME']));
    expect(
      candidates,
      containsAll([
        'Home1',
        'Home12',
        'Home123',
        'Home1234',
        'Home!',
        'Home!!',
        'Home123!',
        'Home2024',
        'Home2025',
        'Home2026',
        'Home2024!',
      ]),
    );
  });

  test('añade años solo a la variante base y capitalizada', () {
    final candidates = HashcatSsidCandidates.generate(['Home']);
    expect(candidates, contains('Home1990'));
    expect(candidates, contains('Home2030'));
    expect(candidates, isNot(contains('home1990')));
    expect(candidates, isNot(contains('HOME1990')));
  });

  test('capitaliza el SSID', () {
    final candidates = HashcatSsidCandidates.generate(['WIFI']);
    expect(candidates, contains('Wifi'));
    expect(candidates, contains('Wifi1990'));
  });

  test('respeta maxCandidates desde el principio', () {
    expect(HashcatSsidCandidates.generate(['Home'], maxCandidates: 5), [
      'Home',
      'Home1',
      'Home12',
      'Home123',
      'Home1234',
    ]);
    expect(HashcatSsidCandidates.generate(['Home'], maxCandidates: 0), isEmpty);
    expect(
      HashcatSsidCandidates.generate(['Home'], maxCandidates: -1),
      isEmpty,
    );
  });

  test('no duplica candidatos entre SSID repetidos', () {
    final once = HashcatSsidCandidates.generate(['Home']);
    final repeated = HashcatSsidCandidates.generate(['Home', 'Home']);
    expect(repeated, once);

    final mixed = HashcatSsidCandidates.generate(['Home', 'home']);
    expect(mixed.toSet().length, mixed.length);
    expect(mixed, isNot(once));
  });

  test('genera variantes con separadores solo si existen', () {
    final dashed = HashcatSsidCandidates.generate(['my-net']);
    expect(dashed, contains('my_net'));
    expect(dashed, contains('my_net1'));

    final spaced = HashcatSsidCandidates.generate(['my net']);
    expect(spaced, contains('my_net'));
    expect(spaced, contains('my-net'));

    final underscored = HashcatSsidCandidates.generate(['my_net']);
    expect(underscored, contains('my-net'));

    final plain = HashcatSsidCandidates.generate(['casa']);
    expect(plain, isNot(contains('casa-')));
    expect(plain, isNot(contains('casa_')));
  });

  test('capitaliza SSID con separadores y añade años', () {
    final candidates = HashcatSsidCandidates.generate(['wifi-GUEST']);
    expect(candidates, contains('Wifi-guest'));
    expect(candidates, contains('Wifi-guest1990'));
  });

  test('recorta espacios y elimina saltos de línea', () {
    final trimmed = HashcatSsidCandidates.generate(['  Home  ']);
    expect(trimmed.first, 'Home');
    for (final candidate in trimmed) {
      expect(candidate, candidate.trim());
    }

    final multiline = HashcatSsidCandidates.generate(['my\nnet']);
    expect(multiline.first, 'mynet');
    for (final candidate in multiline) {
      expect(candidate.contains('\n'), isFalse);
      expect(candidate.contains('\r'), isFalse);
    }
  });

  test('todos los candidatos son únicos y no vacíos', () {
    final candidates = HashcatSsidCandidates.generate([
      'Casa',
      'casa',
      'mi-red',
    ]);
    expect(candidates, isNotEmpty);
    expect(candidates.toSet(), hasLength(candidates.length));
    expect(candidates, everyElement(isNotEmpty));
  });
}
