import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/vulnerabilities/entities/vuln_command_spec.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_context.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/services/command_builder/vuln_command_builder.dart';

void main() {
  const builder = VulnCommandBuilder();
  const target = VulnTarget([192, 168, 1, 10]);
  const context = VulnScanContext(
    scanPortsText: '80,8080',
    webPortsText: '80,8082',
    scanPorts: [80, 8080],
    webPorts: [80, 8082],
    webUrls: ['http://192.168.1.10:8082/'],
    probeHttps: false,
  );

  test('Naabu usa la lista de puertos y JSONL', () {
    final spec = builder
        .buildStep(VulnDetectionTool.naabu, target, context: context)
        .valueOrNull;
    expect(spec, isNotNull);
    expect(spec!.executable, 'naabu');
    expect(spec.arguments, containsAllInOrder(['-p', '80,8080']));
    expect(spec.arguments, contains('-json'));
    expect(spec.outputFormat, VulnReportFormat.naabuJsonl);
  });

  test('Nuclei usa las URLs descubiertas', () {
    final spec = builder
        .buildStep(VulnDetectionTool.nuclei, target, context: context)
        .valueOrNull;
    expect(spec, isNotNull);
    expect(spec!.executable, 'nuclei');
    expect(
      spec.arguments,
      containsAllInOrder(['-u', 'http://192.168.1.10:8082/']),
    );
    expect(spec.outputFormat, VulnReportFormat.nucleiJsonl);
  });

  test('Nikto escribe un reporte JSON temporal', () {
    final spec = builder
        .buildStep(
          VulnDetectionTool.nikto,
          target,
          context: context,
          outputPath: '/tmp/nikto.json',
          webUrl: 'http://192.168.1.10:8082/',
        )
        .valueOrNull;
    expect(spec, isNotNull);
    expect(spec!.executable, 'nikto');
    expect(
      spec.arguments,
      containsAllInOrder(['-h', 'http://192.168.1.10:8082/']),
    );
    expect(spec.arguments, containsAllInOrder(['-output', '/tmp/nikto.json']));
    expect(spec.outputFormat, VulnReportFormat.niktoJson);
  });

  test('Wapiti escribe un reporte JSON temporal', () {
    final spec = builder
        .buildStep(
          VulnDetectionTool.wapiti,
          target,
          context: context,
          outputPath: '/tmp/wapiti.json',
          webUrl: 'http://192.168.1.10:8082/',
        )
        .valueOrNull;
    expect(spec, isNotNull);
    expect(spec!.executable, 'wapiti');
    expect(
      spec.arguments,
      containsAllInOrder(['-f', 'json', '-o', '/tmp/wapiti.json']),
    );
    expect(spec.outputFormat, VulnReportFormat.wapitiJson);
  });

  test('el perfil profundo amplía Nuclei y combina Nmap vuln+vulners', () {
    const deep = VulnScanContext(
      scanPortsText: '22,80,443',
      webPortsText: '80,443',
      scanPorts: [22, 80, 443],
      webPorts: [80, 443],
      webUrls: ['http://192.168.1.10/', 'https://192.168.1.10/'],
      probeHttps: true,
      deepScan: true,
    );

    final nuclei = builder
        .buildStep(VulnDetectionTool.nuclei, target, context: deep)
        .valueOrNull;
    expect(nuclei, isNotNull);
    expect(
      nuclei!.arguments,
      containsAllInOrder([
        '-severity',
        'critical,high,medium,low,info',
        '-rate-limit',
        '150',
      ]),
    );

    final nmap = builder
        .buildStep(
          VulnDetectionTool.nmapVuln,
          target,
          context: deep,
          outputPath: '/tmp/nmap.xml',
        )
        .valueOrNull;
    expect(nmap, isNotNull);
    expect(nmap!.arguments, containsAllInOrder(['--script', 'vuln,vulners']));
  });

  test('Nmap agrega -oX y el objetivo', () {
    final spec = builder
        .buildStep(
          VulnDetectionTool.nmapVuln,
          target,
          context: context,
          outputPath: '/tmp/nmap.xml',
        )
        .valueOrNull;
    expect(spec, isNotNull);
    expect(spec!.executable, 'nmap');
    expect(spec.arguments, contains('-Pn'));
    expect(spec.arguments, containsAllInOrder(['-p', '80,8080']));
    expect(spec.arguments, containsAllInOrder(['-oX', '/tmp/nmap.xml']));
    expect(spec.arguments.last, '192.168.1.10');
    expect(spec.outputFormat, VulnReportFormat.nmapXml);
  });

  test('webProbe no se ejecuta por CLI', () {
    final result = builder.buildStep(
      VulnDetectionTool.webProbe,
      target,
      context: context,
    );
    expect(result.isFailure, isTrue);
  });

  test('parsePortList expande rangos y rechaza valores inválidos', () {
    expect(parsePortList('80,443,8000-8002'), [80, 443, 8000, 8001, 8002]);
    expect(parsePortList('0,80'), isEmpty);
    expect(parsePortList('80-70'), isEmpty);
  });
}
