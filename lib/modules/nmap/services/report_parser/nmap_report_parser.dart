import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_input.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';

/// Parses `nmap -oX` XML into [NmapScanReport].
///
/// Nmap XML is small, predictable and machine-generated, so a compact parser is
/// used instead of pulling a full XML package into the 512 MB target. The
/// parser is strict about well-formed tags but tolerant about unknown elements:
/// they are simply ignored.
final class NmapReportParser implements INmapReportParser {
  const NmapReportParser();

  static final RegExp _namePattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_.:-]*$');
  static final RegExp _entityPattern = RegExp(
    r'&(#[xX]?[0-9a-fA-F]+|[A-Za-z][A-Za-z0-9]*);',
  );

  @override
  ParseNmapReportOutput parse(ParseNmapReportInput input) {
    if (input.xml.trim().isEmpty) {
      return const ParseNmapReportFailed(
        CouldNotExecute(
          'nmap_report_empty',
          details: 'El escaneo no generó un reporte XML.',
        ),
      );
    }
    try {
      final root = _parseDocument(input.xml);
      if (root.name != 'nmaprun') {
        return ParseNmapReportFailed(
          CouldNotExecute(
            'nmap_report_invalid_root',
            details: 'Se esperaba <nmaprun> y se encontró <${root.name}>.',
          ),
        );
      }
      return ParseNmapReportSuccess(_toReport(root));
    } on FormatException catch (error) {
      return ParseNmapReportFailed(
        CouldNotExecute('nmap_report_parse_failed', details: error.message),
      );
    }
  }

  NmapScanReport _toReport(_XmlNode root) {
    final hosts = <NmapHost>[
      for (final host in root.childrenNamed('host')) _toHost(host),
    ];
    final runStatsNode = root.child('runstats');
    final finished = runStatsNode?.child('finished');
    final hostsNode = runStatsNode?.child('hosts');
    final stats = NmapRunStats(
      elapsedSeconds: _roundSeconds(finished?.attr('elapsed')),
      exitCode: _parseInt(finished?.attr('exit')),
      hostsUp: _parseInt(hostsNode?.attr('up')) ?? 0,
      hostsDown: _parseInt(hostsNode?.attr('down')) ?? 0,
      hostsTotal: _parseInt(hostsNode?.attr('total')) ?? 0,
    );

    return NmapScanReport(
      hosts: hosts,
      stats: stats,
      commandLine: _nonEmpty(root.attr('args')),
      startedAt: _dateFromEpoch(root.attr('start')),
      finishedAt: _dateFromEpoch(finished?.attr('time')),
    );
  }

  NmapHost _toHost(_XmlNode node) {
    final statusNode = node.child('status');
    final addresses = <NmapAddress>[
      for (final address in node.childrenNamed('address'))
        if (_nonEmpty(address.attr('addr')) != null)
          NmapAddress(
            address: address.attr('addr')!.trim(),
            type: _nonEmpty(address.attr('addrtype')) ?? 'unknown',
            vendor: _nonEmpty(address.attr('vendor')),
          ),
    ];
    final hostnames = <String>[
      for (final hostname
          in node.child('hostnames')?.childrenNamed('hostname') ??
              const <_XmlNode>[])
        if (_nonEmpty(hostname.attr('name')) != null)
          hostname.attr('name')!.trim(),
    ];

    final portsNode = node.child('ports');
    final ports = <NmapPort>[];
    for (final port in portsNode?.childrenNamed('port') ?? const <_XmlNode>[]) {
      final parsed = _toPort(port);
      if (parsed != null) ports.add(parsed);
    }
    final extraPorts = <NmapExtraPorts>[
      for (final extra
          in portsNode?.childrenNamed('extraports') ?? const <_XmlNode>[])
        NmapExtraPorts(
          state: _nonEmpty(extra.attr('state')) ?? 'unknown',
          count: _parseInt(extra.attr('count')) ?? 0,
          protocol: _nonEmpty(extra.child('extrareasons')?.attr('proto')),
          reason: _nonEmpty(extra.child('extrareasons')?.attr('reason')),
        ),
    ];

    final osNode = node.child('os');
    final osMatches = <NmapOsMatch>[
      for (final match
          in osNode?.childrenNamed('osmatch') ?? const <_XmlNode>[])
        NmapOsMatch(
          name: _nonEmpty(match.attr('name')) ?? 'SO desconocido',
          accuracy: _parseInt(match.attr('accuracy')) ?? 0,
          classes: [
            for (final osClass in match.childrenNamed('osclass'))
              NmapOsClass(
                type: _nonEmpty(osClass.attr('type')),
                vendor: _nonEmpty(osClass.attr('vendor')),
                osFamily: _nonEmpty(osClass.attr('osfamily')),
                osGen: _nonEmpty(osClass.attr('osgen')),
                accuracy: _parseInt(osClass.attr('accuracy')),
                cpes: [
                  for (final cpe in osClass.childrenNamed('cpe'))
                    if (_nonEmpty(cpe.text.toString()) != null)
                      cpe.text.toString().trim(),
                ],
              ),
          ],
        ),
    ];

    final scripts = <NmapScript>[
      for (final script
          in node.child('hostscript')?.childrenNamed('script') ??
              const <_XmlNode>[])
        _toScript(script),
    ];

    final trace = <NmapHop>[
      for (final hop
          in node.child('trace')?.childrenNamed('hop') ?? const <_XmlNode>[])
        NmapHop(
          ttl: _parseInt(hop.attr('ttl')) ?? 0,
          address:
              _nonEmpty(hop.attr('ipaddr')) ??
              _nonEmpty(hop.attr('host')) ??
              '?',
          host: _nonEmpty(hop.attr('host')),
          rtt: _parseDouble(hop.attr('rtt')),
        ),
    ];

    final primary = _primaryAddress(addresses);
    final srtt = _parseInt(node.child('times')?.attr('srtt'));

    return NmapHost(
      address: primary?.address ?? 'desconocido',
      status: _hostStatus(statusNode?.attr('state')),
      addresses: addresses,
      hostnames: hostnames,
      reason: _nonEmpty(statusNode?.attr('reason')),
      ports: ports,
      extraPorts: extraPorts,
      scripts: scripts,
      osMatches: osMatches,
      trace: trace,
      uptimeSeconds: _parseInt(node.child('uptime')?.attr('seconds')),
      distance: _parseInt(node.child('distance')?.attr('value')),
      latencyMs: srtt == null ? null : srtt / 1000,
    );
  }

  NmapPort? _toPort(_XmlNode node) {
    final port = _parseInt(node.attr('portid'));
    if (port == null) return null;
    final stateNode = node.child('state');
    final serviceNode = node.child('service');
    return NmapPort(
      port: port,
      protocol: _nonEmpty(node.attr('protocol')) ?? 'tcp',
      state: _nonEmpty(stateNode?.attr('state')) ?? 'unknown',
      service: _nonEmpty(serviceNode?.attr('name')) ?? '',
      reason: _nonEmpty(stateNode?.attr('reason')),
      product: _nonEmpty(serviceNode?.attr('product')),
      version: _nonEmpty(serviceNode?.attr('version')),
      extraInfo: _nonEmpty(serviceNode?.attr('extrainfo')),
      osType: _nonEmpty(serviceNode?.attr('ostype')),
      deviceType: _nonEmpty(serviceNode?.attr('devicetype')),
      tunnel: _nonEmpty(serviceNode?.attr('tunnel')),
      cpes: [
        for (final cpe
            in serviceNode?.childrenNamed('cpe') ?? const <_XmlNode>[])
          if (_nonEmpty(cpe.text.toString()) != null)
            cpe.text.toString().trim(),
      ],
      scripts: [
        for (final script in node.childrenNamed('script')) _toScript(script),
      ],
    );
  }

  NmapScript _toScript(_XmlNode node) {
    return NmapScript(
      id: _nonEmpty(node.attr('id')) ?? 'script',
      output: node.attr('output')?.trim() ?? '',
    );
  }

  NmapAddress? _primaryAddress(List<NmapAddress> addresses) {
    for (final address in addresses) {
      if (address.type == 'ipv4' || address.type == 'ipv6') return address;
    }
    return addresses.isEmpty ? null : addresses.first;
  }

  NmapHostStatus _hostStatus(String? state) {
    return switch (state) {
      'up' => NmapHostStatus.up,
      'down' => NmapHostStatus.down,
      _ => NmapHostStatus.unknown,
    };
  }

  DateTime? _dateFromEpoch(String? raw) {
    final seconds = _parseInt(raw);
    if (seconds == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }

  int? _roundSeconds(String? raw) {
    final value = _parseDouble(raw);
    return value?.round();
  }

  int? _parseInt(String? raw) => raw == null ? null : int.tryParse(raw.trim());

  double? _parseDouble(String? raw) =>
      raw == null ? null : double.tryParse(raw.trim());

  String? _nonEmpty(String? raw) {
    final value = raw?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  _XmlNode _parseDocument(String source) {
    final document = _XmlNode('#document');
    final stack = <_XmlNode>[document];
    var index = source.startsWith('\uFEFF') ? 1 : 0;

    while (index < source.length) {
      final tagStart = source.indexOf('<', index);
      if (tagStart < 0) {
        _appendText(stack.last, source.substring(index));
        break;
      }
      if (tagStart > index) {
        _appendText(stack.last, source.substring(index, tagStart));
      }
      if (source.startsWith('<!--', tagStart)) {
        final end = source.indexOf('-->', tagStart + 4);
        if (end < 0) throw const FormatException('Comentario sin cerrar.');
        index = end + 3;
        continue;
      }
      if (source.startsWith('<![CDATA[', tagStart)) {
        final end = source.indexOf(']]>', tagStart + 9);
        if (end < 0) throw const FormatException('CDATA sin cerrar.');
        stack.last.text.write(source.substring(tagStart + 9, end));
        index = end + 3;
        continue;
      }
      if (source.startsWith('<?', tagStart)) {
        final end = source.indexOf('?>', tagStart + 2);
        if (end < 0) throw const FormatException('Instrucción sin cerrar.');
        index = end + 2;
        continue;
      }
      if (source.startsWith('<!', tagStart)) {
        final end = _findTagEnd(source, tagStart + 2);
        if (end < 0) throw const FormatException('Declaración sin cerrar.');
        index = end + 1;
        continue;
      }

      final end = _findTagEnd(source, tagStart + 1);
      if (end < 0) throw const FormatException('Etiqueta sin cerrar.');
      final raw = source.substring(tagStart + 1, end).trim();
      if (raw.isEmpty) throw const FormatException('Etiqueta vacía.');

      if (raw.startsWith('/')) {
        final closing = raw.substring(1).trim();
        if (closing.isEmpty || !_namePattern.hasMatch(closing)) {
          throw FormatException('Etiqueta de cierre no válida: $closing');
        }
        if (stack.length == 1) {
          throw FormatException('Cierre sin apertura: $closing');
        }
        final open = stack.removeLast();
        if (open.name != closing) {
          throw FormatException(
            'Se esperaba </${open.name}> y se encontró </$closing>.',
          );
        }
        index = end + 1;
        continue;
      }

      final selfClosing = raw.endsWith('/');
      final content = selfClosing
          ? raw.substring(0, raw.length - 1).trimRight()
          : raw;
      final nameEnd = _firstWhitespace(content);
      final name = nameEnd < 0 ? content : content.substring(0, nameEnd);
      if (!_namePattern.hasMatch(name)) {
        throw FormatException('Nombre de etiqueta no válido: $name');
      }
      final attributes = _parseAttributes(
        nameEnd < 0 ? '' : content.substring(nameEnd),
      );
      final node = _XmlNode(name, attributes);
      stack.last.children.add(node);
      if (!selfClosing) stack.add(node);
      index = end + 1;
    }

    if (stack.length != 1) {
      throw FormatException('Etiqueta sin cerrar: ${stack.last.name}');
    }
    if (document.children.length != 1) {
      throw const FormatException(
        'El documento debe tener un único elemento raíz.',
      );
    }
    return document.children.single;
  }

  void _appendText(_XmlNode node, String raw) {
    node.text.write(_decodeEntities(raw));
  }

  int _findTagEnd(String source, int start) {
    String? quote;
    for (var index = start; index < source.length; index++) {
      final char = source[index];
      if (quote != null) {
        if (char == quote) quote = null;
      } else if (char == '"' || char == "'") {
        quote = char;
      } else if (char == '>') {
        return index;
      }
    }
    return -1;
  }

  int _firstWhitespace(String value) {
    for (var index = 0; index < value.length; index++) {
      if (_isWhitespace(value.codeUnitAt(index))) return index;
    }
    return -1;
  }

  Map<String, String> _parseAttributes(String raw) {
    final attributes = <String, String>{};
    var index = 0;
    while (index < raw.length) {
      while (index < raw.length && _isWhitespace(raw.codeUnitAt(index))) {
        index++;
      }
      if (index >= raw.length) break;

      final nameStart = index;
      while (index < raw.length &&
          !_isWhitespace(raw.codeUnitAt(index)) &&
          raw[index] != '=') {
        index++;
      }
      final name = raw.substring(nameStart, index);
      if (name.isEmpty || !_namePattern.hasMatch(name)) {
        throw FormatException('Atributo no válido: $name');
      }
      while (index < raw.length && _isWhitespace(raw.codeUnitAt(index))) {
        index++;
      }
      if (index >= raw.length || raw[index] != '=') {
        throw FormatException('Falta "=" en el atributo $name.');
      }
      index++;
      while (index < raw.length && _isWhitespace(raw.codeUnitAt(index))) {
        index++;
      }
      if (index >= raw.length) {
        throw FormatException('Falta el valor del atributo $name.');
      }
      final quote = raw[index];
      if (quote != '"' && quote != "'") {
        throw FormatException('Valor sin comillas en $name.');
      }
      index++;
      final valueStart = index;
      while (index < raw.length && raw[index] != quote) {
        index++;
      }
      attributes[name] = _decodeEntities(raw.substring(valueStart, index));
      index++;
    }
    return attributes;
  }

  String _decodeEntities(String value) {
    if (!value.contains('&')) return value;
    return value.replaceAllMapped(_entityPattern, (match) {
      final entity = match.group(1)!;
      switch (entity) {
        case 'amp':
          return '&';
        case 'lt':
          return '<';
        case 'gt':
          return '>';
        case 'quot':
          return '"';
        case 'apos':
          return "'";
      }
      if (entity.startsWith('#x') || entity.startsWith('#X')) {
        return _codePoint(entity.substring(2), radix: 16) ?? match.group(0)!;
      }
      if (entity.startsWith('#')) {
        return _codePoint(entity.substring(1)) ?? match.group(0)!;
      }
      return match.group(0)!;
    });
  }

  String? _codePoint(String value, {int radix = 10}) {
    final code = int.tryParse(value, radix: radix);
    if (code == null || code < 0 || code > 0x10FFFF) return null;
    return String.fromCharCode(code);
  }

  bool _isWhitespace(int codeUnit) =>
      codeUnit == 0x20 ||
      codeUnit == 0x09 ||
      codeUnit == 0x0A ||
      codeUnit == 0x0D;
}

/// Tiny XML tree node. Nmap reports are flat enough that this is sufficient.
final class _XmlNode {
  _XmlNode(this.name, [this.attributes = const {}]);

  final String name;
  final Map<String, String> attributes;
  final List<_XmlNode> children = [];
  final StringBuffer text = StringBuffer();

  String? attr(String key) => attributes[key];

  _XmlNode? child(String name) {
    for (final child in children) {
      if (child.name == name) return child;
    }
    return null;
  }

  List<_XmlNode> childrenNamed(String name) => [
    for (final child in children)
      if (child.name == name) child,
  ];
}
