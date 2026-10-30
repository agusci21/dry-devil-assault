import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_mode_detector.dart';

void main() {
  test('detecta los formatos soportados como modo 22000', () {
    expect(HashcatModeDetector.detect('/tmp/cap.hc22000'), 22000);
    expect(HashcatModeDetector.detect('/tmp/cap.22000'), 22000);
    expect(HashcatModeDetector.detect('/tmp/cap.cap'), 22000);
    expect(HashcatModeDetector.detect('/tmp/cap.pcapng'), 22000);
    expect(HashcatModeDetector.detect('/tmp/CAP.HC22000'), 22000);
  });

  test('una ruta sin extensión cae en el modo por defecto', () {
    expect(HashcatModeDetector.detect('/tmp/captura'), 22000);
    expect(HashcatModeDetector.detect('captura'), 22000);
    expect(HashcatModeDetector.detect('/tmp/a.b/captura'), 22000);
  });

  test('el override positivo gana', () {
    expect(HashcatModeDetector.detect('/tmp/cap.cap', forced: 16800), 16800);
    expect(HashcatModeDetector.detect('/tmp/cap.cap', forced: 22001), 22001);
  });

  test('un override no positivo se ignora', () {
    expect(HashcatModeDetector.detect('/tmp/cap.cap', forced: 0), 22000);
    expect(HashcatModeDetector.detect('/tmp/cap.cap', forced: -5), 22000);
  });

  test('isSupportedExtension reconoce solo capturas', () {
    expect(HashcatModeDetector.isSupportedExtension('cap.hc22000'), isTrue);
    expect(HashcatModeDetector.isSupportedExtension('cap.22000'), isTrue);
    expect(HashcatModeDetector.isSupportedExtension('cap.cap'), isTrue);
    expect(HashcatModeDetector.isSupportedExtension('cap.PCAPNG'), isTrue);
    expect(HashcatModeDetector.isSupportedExtension('cap.txt'), isFalse);
    expect(HashcatModeDetector.isSupportedExtension('captura'), isFalse);
    expect(HashcatModeDetector.isSupportedExtension('/tmp/a.b/file'), isFalse);
  });
}
