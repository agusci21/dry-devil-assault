import 'dart:convert';

import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';

/// Parses the stable, machine-readable parts of `hcxdumptool`/`iw` output.
///
/// hcxdumptool's real-time display redraws an ANSI table, so the parser must be
/// tolerant of escape sequences and duplicate rows. Only high-value events are
/// returned; raw lines never reach the UI state.
abstract interface class IHandshakeParser {
  HcxVersion? parseVersion(String output);

  HcxToolInfo? parseToolInfo(String dumpOutput, String convertOutput);

  List<WirelessInterface> parseInterfaces({
    required String devicesOutput,
    required String listOutput,
  });

  WifiAccessPoint? parseScanLine(String line, HcxVersion version);

  /// Parses the blocks printed by `iw dev <iface> scan`.
  List<WifiAccessPoint> parseIwScan(String output);

  /// Parses one terse row printed by
  /// `nmcli -t -f BSSID,SSID,CHAN,SIGNAL,SECURITY device wifi list`.
  WifiAccessPoint? parseNmcliScanLine(String line);

  /// Parses one `airodump-ng` stdout line (handshake detection, warnings).
  HandshakeEvent? parseAirmonCaptureLine(String line, DateTime timestamp);

  HandshakeEvent? parseCaptureLine(
    String line,
    HcxVersion version,
    DateTime timestamp,
  );

  HandshakeEvent? parseStderrLine(String line, DateTime timestamp);

  HandshakeConversion parseConversion(
    List<String> hashLines, {
    String? targetBssid,
  });

  /// Keeps only the valid hash lines that belong to [targetBssid].
  ///
  /// When no target is given the input is returned untouched, so comments and
  /// formatting survive a no-target conversion.
  List<String> filterHashLines(List<String> hashLines, {String? targetBssid});

  String normalizeBssid(String value);

  /// Reads the `type` field from `iw dev <iface> info`.
  WirelessInterfaceMode parseInterfaceMode(String output);

  /// Returns the bands advertised by `iw phy <phy> info`.
  ///
  /// Uses the `iw` numbering: `1` = 2.4 GHz (`Band 1:`) and `2` = 5 GHz
  /// (`Band 2:`). Empty when the output has no band sections.
  Set<int> parseSupportedBands(String phyInfo);
}

/// Pure parser implementation shared by the repository and the cubit.
final class HandshakeParser implements IHandshakeParser {
  const HandshakeParser();

  static final RegExp _ansi = RegExp(r'\x1B\[[0-9;?]*[a-zA-Z]');
  static final RegExp _versionLine = RegExp(
    r'hcx(?:dumptool|pcapngtool)\s+(\d+)(?:\.(\d+))?',
    caseSensitive: false,
  );
  static final RegExp _v7Scan = RegExp(
    r'^\s*(\d+)\|\s*[0-9:]*\s*\|\s*[0-9:]*\s*\|\s*(-?\d+)\|\s*([0-9a-fA-F]{12})\|(.*)$',
  );
  static final RegExp _v6Scan = RegExp(
    r'^\s*([0-9a-fA-F]{12})\s+(\d+)\s+(\d+)\s+(-?\d+)\s+(\d+)\s+(\d+)\s*(.*)$',
  );
  static final RegExp _v63Scan = RegExp(
    r'^\s*(\d+)\s+(\d+)\s+.+?\s([0-9a-fA-F]{12})\s+(.*?)\s*(?:\[\d+\])?\s*$',
  );
  static final RegExp _v7Capture = RegExp(
    r'^(\d{2}:\d{2}:\d{2})\s+(M123|M12ROGUE|M12RG|M12|PMKID)\s+([0-9a-fA-F]{12})\s+([0-9a-fA-F]{12})\s*(.*)$',
  );
  // 6.3.x prints a fixed-width AP table instead of the 7.x `M123` lines:
  //   [  6] 14:22:01 + + + + aabbccddeeff MiRed
  // Columns after the time are R, M1, M1M2M3, PMKID and AKM, each one
  // character (`+` or space) and separated by a literal space.
  static final RegExp _v63CaptureRow = RegExp(
    r'^\s*\[\s*\d+\]\s+(\d{2}:\d{2}:\d{2}) (.) (.) (.) (.) (.) ([0-9a-fA-F]{12}) ?(.*)$',
  );
  static final RegExp _v6Capture = RegExp(
    r'^(\d{2}:\d{2}:\d{2})\s+\d+/\d+\s+([0-9a-fA-F]{12})\s+([0-9a-fA-F]{12})\s+(.*?)\s*\[(EAPOL|PMKID|PMKIDROGUE):([^\]]+)\]',
  );
  static final RegExp _hex12 = RegExp(r'^[0-9a-fA-F]{12}$');
  static final RegExp _hex = RegExp(r'^[0-9a-fA-F]+$');
  static final RegExp _iwBss = RegExp(
    r'^BSS\s+([0-9a-fA-F]{2}(?::[0-9a-fA-F]{2}){5})',
  );
  static final RegExp _nmcliBssid = RegExp(
    r'^[0-9a-fA-F]{2}(?::[0-9a-fA-F]{2}){5}$',
  );
  static final RegExp _iwFreq = RegExp(r'^freq:\s*(\d+)');
  static final RegExp _iwSignal = RegExp(r'^signal:\s*(-?\d+(?:\.\d+)?)');
  static final RegExp _iwSsid = RegExp(r'^SSID:\s?(.*)$');
  static final RegExp _airmonHandshake = RegExp(
    r'WPA handshake:\s*([0-9a-fA-F]{2}(?:[:-][0-9a-fA-F]{2}){5})',
    caseSensitive: false,
  );
  static final RegExp _airmonApRow = RegExp(
    r'^([0-9a-fA-F]{2}(?::[0-9a-fA-F]{2}){5})\s+(-?\d+)(?:\s|$)',
  );
  static final RegExp _airmonClientRow = RegExp(
    r'^([0-9a-fA-F]{2}(?::[0-9a-fA-F]{2}){5})\s+'
    r'([0-9a-fA-F]{2}(?::[0-9a-fA-F]{2}){5})\s+(-?\d+)(?:\s|$)',
  );
  static final RegExp _airmonUnassociatedRow = RegExp(
    r'^\(not associated\)\s+([0-9a-fA-F]{2}(?::[0-9a-fA-F]{2}){5})'
    r'\s+(-?\d+)(?:\s|$)',
  );
  static final RegExp _airmonColumnSplit = RegExp(r'\s{2,}');

  @override
  HcxVersion? parseVersion(String output) {
    final match = _versionLine.firstMatch(output);
    if (match == null) return null;
    final major = int.tryParse(match.group(1)!);
    if (major == null) return null;
    final minor = int.tryParse(match.group(2) ?? '');
    return HcxVersion.fromVersion(major, minor);
  }

  @override
  HcxToolInfo? parseToolInfo(String dumpOutput, String convertOutput) {
    final version = parseVersion(dumpOutput);
    if (version == null) return null;
    final dump = _firstLine(dumpOutput);
    final convert = _firstLine(convertOutput);
    return HcxToolInfo(
      version: version,
      dumpToolVersion: dump,
      convertToolVersion: convert,
    );
  }

  @override
  List<WirelessInterface> parseInterfaces({
    required String devicesOutput,
    required String listOutput,
  }) {
    final monitorPhys = _parseMonitorPhys(listOutput);
    final bandsByPhy = _parseBandsByPhy(listOutput);
    final interfaces = <WirelessInterface>[];
    int? phy;
    String? name;
    var type = 'unknown';
    int? channel;
    int? frequency;

    void flush() {
      final current = name;
      if (current == null || current.trim().isEmpty) return;
      interfaces.add(
        WirelessInterface(
          name: current.trim(),
          phy: phy,
          type: type,
          channel: channel,
          frequencyMhz: frequency,
          monitorSupported: phy != null && monitorPhys.contains(phy),
          bands: phy == null ? const {} : bandsByPhy[phy] ?? const {},
        ),
      );
    }

    for (final raw in devicesOutput.split('\n')) {
      final line = _clean(raw).trimLeft();
      final phyMatch = RegExp(r'^phy#(\d+)').firstMatch(line);
      if (phyMatch != null) {
        flush();
        phy = int.tryParse(phyMatch.group(1)!);
        name = null;
        type = 'unknown';
        channel = null;
        frequency = null;
        continue;
      }
      final ifaceMatch = RegExp(r'^Interface\s+(\S+)').firstMatch(line);
      if (ifaceMatch != null) {
        flush();
        name = ifaceMatch.group(1);
        type = 'unknown';
        channel = null;
        frequency = null;
        continue;
      }
      final typeMatch = RegExp(r'^type\s+(\S+)').firstMatch(line);
      if (typeMatch != null) {
        type = typeMatch.group(1)!;
        continue;
      }
      final channelMatch = RegExp(r'^channel\s+(\d+)\s*\((\d+)\s*MHz\)')
          .firstMatch(line);
      if (channelMatch != null) {
        channel = int.tryParse(channelMatch.group(1)!);
        frequency = int.tryParse(channelMatch.group(2)!);
      }
    }
    flush();
    interfaces.sort((a, b) => a.name.compareTo(b.name));
    return interfaces;
  }

  @override
  WifiAccessPoint? parseScanLine(String line, HcxVersion version) {
    final clean = _clean(line);
    if (clean.isEmpty) return null;
    return switch (version) {
      HcxVersion.v7 => _parseV7Scan(clean),
      HcxVersion.v63 => _parseV63Scan(clean),
      HcxVersion.v6 => _parseV6Scan(clean),
    };
  }

  @override
  List<WifiAccessPoint> parseIwScan(String output) {
    final byBssid = <String, WifiAccessPoint>{};
    var bssid = '';
    int? frequency;
    var signal = 0;
    String? ssid;
    var hasRsn = false;
    var hasWpa = false;

    void flush() {
      final current = bssid;
      final currentSsid = ssid;
      final currentFrequency = frequency;
      if (current.isEmpty ||
          currentSsid == null ||
          currentSsid.trim().isEmpty ||
          currentFrequency == null) {
        return;
      }
      final channel = _channelForFrequency(currentFrequency);
      if (channel == null) return;
      final accessPoint = WifiAccessPoint(
        bssid: normalizeBssid(current),
        ssid: currentSsid.trim(),
        channel: channel,
        frequencyMhz: currentFrequency,
        signalDbm: signal,
        security: hasRsn
            ? 'WPA2'
            : hasWpa
            ? 'WPA'
            : 'abierta',
      );
      final previous = byBssid[accessPoint.bssid];
      if (previous == null || previous.signalDbm < accessPoint.signalDbm) {
        byBssid[accessPoint.bssid] = accessPoint;
      }
    }

    for (final raw in output.split('\n')) {
      final line = _clean(raw).trimLeft();
      final bssMatch = _iwBss.firstMatch(line);
      if (bssMatch != null) {
        flush();
        bssid = bssMatch.group(1)!;
        frequency = null;
        signal = 0;
        ssid = null;
        hasRsn = false;
        hasWpa = false;
        continue;
      }
      if (bssid.isEmpty) continue;
      final freqMatch = _iwFreq.firstMatch(line);
      if (freqMatch != null) {
        frequency = int.tryParse(freqMatch.group(1)!);
        continue;
      }
      final signalMatch = _iwSignal.firstMatch(line);
      if (signalMatch != null) {
        signal = double.tryParse(signalMatch.group(1)!)?.round() ?? 0;
        continue;
      }
      final ssidMatch = _iwSsid.firstMatch(line);
      if (ssidMatch != null) {
        ssid = ssidMatch.group(1);
        continue;
      }
      if (line.startsWith('RSN:')) {
        hasRsn = true;
        continue;
      }
      if (line.startsWith('WPA:')) {
        hasWpa = true;
      }
    }
    flush();
    final accessPoints = byBssid.values.toList()
      ..sort((a, b) => b.signalDbm.compareTo(a.signalDbm));
    return accessPoints;
  }

  @override
  WifiAccessPoint? parseNmcliScanLine(String line) {
    final clean = _clean(line).trim();
    if (clean.isEmpty) return null;
    final fields = _nmcliFields(clean);
    if (fields.length < 5) return null;
    final bssidRaw = fields[0].trim();
    if (!_nmcliBssid.hasMatch(bssidRaw)) return null;
    final signalPct = int.tryParse(fields[3].trim());
    final channel = int.tryParse(fields[2].trim());
    if (signalPct == null || channel == null) return null;
    if (signalPct < 0 || signalPct > 100 || channel <= 0) return null;
    final frequency = _frequencyForChannel(channel);
    if (frequency == null) return null;
    final ssid = fields[1].trim();
    final security = fields.sublist(4).join(':').trim();
    return WifiAccessPoint(
      bssid: normalizeBssid(bssidRaw),
      ssid: ssid,
      channel: channel,
      frequencyMhz: frequency,
      signalDbm: (signalPct / 2 - 100).round(),
      security: security.isEmpty || security == '--' ? 'abierta' : security,
    );
  }

  /// `nmcli -t` separates fields with `:` and escapes literal `:`/`\` with a
  /// backslash. BSSIDs therefore arrive as `AA\:BB\:...`; older outputs may
  /// still be unescaped, so both forms are accepted.
  List<String> _nmcliFields(String line) {
    final escaped = <String>[];
    final buffer = StringBuffer();
    var escapedChar = false;
    for (final code in line.codeUnits) {
      if (escapedChar) {
        buffer.writeCharCode(code);
        escapedChar = false;
      } else if (code == 0x5c) {
        escapedChar = true;
      } else if (code == 0x3a) {
        escaped.add(buffer.toString());
        buffer.clear();
      } else {
        buffer.writeCharCode(code);
      }
    }
    if (escapedChar) buffer.writeCharCode(0x5c);
    escaped.add(buffer.toString());
    if (escaped.isNotEmpty && _nmcliBssid.hasMatch(escaped.first.trim())) {
      return escaped;
    }

    final plain = line.split(':');
    if (plain.length < 5) return const [];
    final bssid = plain.take(6).join(':');
    if (!_nmcliBssid.hasMatch(bssid)) return const [];
    return [bssid, ...plain.sublist(6)];
  }

  @override
  HandshakeEvent? parseAirmonCaptureLine(String line, DateTime timestamp) {
    final clean = _clean(line).trim();
    if (clean.isEmpty) return null;
    final handshake = _airmonHandshake.firstMatch(clean);
    if (handshake != null) {
      final bssid = normalizeBssid(handshake.group(1)!);
      return HandshakeEvent(
        text: 'Handshake completo capturado en $bssid',
        kind: HandshakeEventKind.complete,
        timestamp: timestamp,
        bssid: bssid,
      );
    }
    final inventory = _parseAirmonInventoryRow(clean, timestamp);
    if (inventory != null) return inventory;
    return parseStderrLine(clean, timestamp);
  }

  /// Classifies one row of the two `airodump-ng` tables by shape.
  ///
  /// airodump-ng redraws the AP and client tables separated by `\r`, so the
  /// parser keeps no section state: an AP row has a numeric PWR as its second
  /// column, an associated client has a station MAC there, and an
  /// unassociated client starts with `(not associated)`.
  HandshakeEvent? _parseAirmonInventoryRow(String line, DateTime timestamp) {
    if (line.startsWith('BSSID')) return null;
    final unassociated = _airmonUnassociatedRow.firstMatch(line);
    if (unassociated != null) {
      final client = normalizeBssid(unassociated.group(1)!);
      return HandshakeEvent(
        text: 'Cliente $client no asociado',
        kind: HandshakeEventKind.client,
        timestamp: timestamp,
        client: client,
      );
    }
    final clientRow = _airmonClientRow.firstMatch(line);
    if (clientRow != null) {
      final bssid = normalizeBssid(clientRow.group(1)!);
      final client = normalizeBssid(clientRow.group(2)!);
      return HandshakeEvent(
        text: 'Cliente $client asociado a $bssid',
        kind: HandshakeEventKind.client,
        timestamp: timestamp,
        bssid: bssid,
        client: client,
      );
    }
    final apRow = _airmonApRow.firstMatch(line);
    if (apRow == null) return null;
    final bssid = normalizeBssid(apRow.group(1)!);
    final columns = line.split(_airmonColumnSplit);
    final ssidRaw = columns.length < 2 ? '' : columns.last.trim();
    if (ssidRaw.isEmpty) return null;
    return HandshakeEvent(
      text: 'AP «$ssidRaw» ($bssid)',
      kind: HandshakeEventKind.accessPoint,
      timestamp: timestamp,
      bssid: bssid,
      ssid: ssidRaw,
    );
  }

  @override
  HandshakeEvent? parseCaptureLine(
    String line,
    HcxVersion version,
    DateTime timestamp,
  ) {
    final clean = _clean(line);
    if (clean.isEmpty) return null;
    final upper = clean.toUpperCase();
    if (upper.contains('WARNING RECEIVE TIMEOUT')) {
      return HandshakeEvent(
        text: 'Sin tramas recibidas: el adaptador o el canal no responden.',
        kind: HandshakeEventKind.warning,
        timestamp: timestamp,
      );
    }
    if (upper.contains('INTERFACE IS NOT ON EXPECTED CHANNEL')) {
      return HandshakeEvent(
        text: 'El adaptador no permanece en el canal esperado.',
        kind: HandshakeEventKind.warning,
        timestamp: timestamp,
      );
    }
    // `--exitoneapol` makes hcxdumptool finish by itself. The process may
    // close the pipe before the M1M2 line reaches the UI, so treat the final
    // message as the handshake event too.
    if (upper.contains('EXIT ON PMKID')) {
      return HandshakeEvent(
        text: 'PMKID detectado; captura finalizada.',
        kind: HandshakeEventKind.pmkid,
        timestamp: timestamp,
      );
    }
    if (upper.contains('EXIT ON EAPOL')) {
      return HandshakeEvent(
        text: 'Handshake detectado; captura finalizada.',
        kind: HandshakeEventKind.complete,
        timestamp: timestamp,
      );
    }
    return switch (version) {
      HcxVersion.v7 => _parseV7Capture(clean, timestamp),
      HcxVersion.v63 => _parseV63Capture(clean, timestamp),
      HcxVersion.v6 => _parseV6Capture(clean, timestamp),
    };
  }

  @override
  HandshakeEvent? parseStderrLine(String line, DateTime timestamp) {
    final clean = _clean(line).trim();
    if (clean.isEmpty) return null;
    final lower = clean.toLowerCase();
    const keywords = [
      'error',
      'failed',
      'not supported',
      'not allowed',
      'permission denied',
      'no such device',
      'busy',
      'warning',
      'requires',
      'unable',
    ];
    if (!keywords.any(lower.contains)) return null;
    final isError =
        lower.contains('error') ||
        lower.contains('failed') ||
        lower.contains('not supported') ||
        lower.contains('permission denied') ||
        lower.contains('unable');
    return HandshakeEvent(
      text: clean,
      kind: isError ? HandshakeEventKind.error : HandshakeEventKind.warning,
      timestamp: timestamp,
    );
  }

  @override
  HandshakeConversion parseConversion(
    List<String> hashLines, {
    String? targetBssid,
  }) {
    final accumulator = <String, _NetworkAccumulator>{};
    var hashCount = 0;
    var eapolCount = 0;
    var pmkidCount = 0;

    for (final raw in filterHashLines(hashLines, targetBssid: targetBssid)) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final fields = line.split('*');
      if (fields.length < 6 || fields[0] != 'WPA') continue;
      final type = fields[1];
      if (type != '01' && type != '02') continue;
      final ap = fields[3].toLowerCase();
      if (!_hex12.hasMatch(ap)) continue;
      final bssid = normalizeBssid(ap);
      final essid = _decodeEssid(fields[5]);
      final network = accumulator.putIfAbsent(
        bssid,
        () => _NetworkAccumulator(bssid: bssid, ssid: essid),
      );
      hashCount++;
      if (type == '01') {
        pmkidCount++;
        network.pmkid++;
      } else {
        eapolCount++;
        network.eapol++;
      }
    }

    final networks = [
      for (final value in accumulator.values)
        HandshakeNetwork(
          bssid: value.bssid,
          ssid: value.ssid,
          eapolCount: value.eapol,
          pmkidCount: value.pmkid,
        ),
    ]..sort((a, b) => a.bssid.compareTo(b.bssid));
    final uniqueEssids = <String>{for (final n in networks) n.ssid};

    return HandshakeConversion(
      hashCount: hashCount,
      eapolCount: eapolCount,
      pmkidCount: pmkidCount,
      essidCount: uniqueEssids.length,
      networks: networks,
    );
  }

  @override
  List<String> filterHashLines(List<String> hashLines, {String? targetBssid}) {
    if (targetBssid == null) return hashLines;
    final target = normalizeBssid(targetBssid)
        .replaceAll(':', '')
        .toLowerCase();
    return [
      for (final raw in hashLines)
        if (_matchesTarget(raw, target)) raw,
    ];
  }

  bool _matchesTarget(String raw, String target) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) return false;
    final fields = line.split('*');
    if (fields.length < 6 || fields[0] != 'WPA') return false;
    final type = fields[1];
    if (type != '01' && type != '02') return false;
    final ap = fields[3].toLowerCase();
    return _hex12.hasMatch(ap) && ap == target;
  }

  @override
  String normalizeBssid(String value) {
    final compact = value
        .replaceAll(':', '')
        .replaceAll('-', '')
        .replaceAll('.', '')
        .toLowerCase();
    if (compact.length != 12) return value.toLowerCase();
    final parts = <String>[
      for (var index = 0; index < 12; index += 2)
        compact.substring(index, index + 2),
    ];
    return parts.join(':');
  }

  @override
  WirelessInterfaceMode parseInterfaceMode(String output) {
    for (final raw in output.split('\n')) {
      final line = _clean(raw).trimLeft();
      final match = RegExp(r'^type\s+(\S+)').firstMatch(line);
      if (match == null) continue;
      return switch (match.group(1)!.toLowerCase()) {
        'monitor' => WirelessInterfaceMode.monitor,
        'managed' => WirelessInterfaceMode.managed,
        _ => WirelessInterfaceMode.unknown,
      };
    }
    return WirelessInterfaceMode.unknown;
  }

  @override
  Set<int> parseSupportedBands(String phyInfo) {
    final bands = <int>{};
    for (final raw in phyInfo.split('\n')) {
      final line = _clean(raw).trimLeft();
      final match = RegExp(r'^Band\s+(\d+)\s*:').firstMatch(line);
      if (match == null) continue;
      final band = int.tryParse(match.group(1)!);
      if (band != null && (band == 1 || band == 2)) bands.add(band);
    }
    return bands;
  }

  HandshakeEvent? _parseV7Capture(String line, DateTime timestamp) {
    final match = _v7Capture.firstMatch(line);
    if (match == null) return null;
    final tag = match.group(2)!;
    final client = normalizeBssid(match.group(3)!);
    final bssid = normalizeBssid(match.group(4)!);
    final ssid = match.group(5)!.trim();
    final name = ssid.isEmpty ? '(red oculta)' : ssid;
    final (kind, text) = switch (tag) {
      'M123' => (
        HandshakeEventKind.complete,
        'Handshake completo en «$name» ($bssid)',
      ),
      'PMKID' => (
        HandshakeEventKind.pmkid,
        'PMKID capturado en «$name» ($bssid)',
      ),
      // M1+M2 contains both nonces and the MIC, so hcxpcapngtool can build a
      // usable EAPOL hash with it. Treat it as complete: waiting for M3 made
      // "detener al primer handshake" run until the time limit on networks
      // that never send M3.
      'M12' => (
        HandshakeEventKind.complete,
        'Handshake M1+M2 capturado en «$name» ($bssid)',
      ),
      'M12RG' || 'M12ROGUE' => (
        HandshakeEventKind.eapol,
        'M1+M2 de AP simulado en «$name» ($bssid)',
      ),
      _ => (
        HandshakeEventKind.eapol,
        'M1+M2 en «$name» ($bssid) — pendiente de confirmar',
      ),
    };
    return HandshakeEvent(
      text: text,
      kind: kind,
      timestamp: timestamp,
      bssid: bssid,
      client: client,
      ssid: ssid.isEmpty ? null : ssid,
    );
  }

  HandshakeEvent? _parseV63Capture(String line, DateTime timestamp) {
    // Some 6.3.x builds can print the newer line format; accept it first.
    final modern = _parseV7Capture(line, timestamp);
    if (modern != null) return modern;

    final match = _v63CaptureRow.firstMatch(line);
    if (match == null) return null;
    final bssid = normalizeBssid(match.group(7)!);
    final ssid = match.group(8)!.trim();
    final name = ssid.isEmpty ? '(red oculta)' : ssid;
    final hasM3 = match.group(4) == '+';
    final hasPmkid = match.group(5) == '+';
    if (!hasM3 && !hasPmkid) return null;
    if (hasPmkid && !hasM3) {
      return HandshakeEvent(
        text: 'PMKID capturado en «$name» ($bssid)',
        kind: HandshakeEventKind.pmkid,
        timestamp: timestamp,
        bssid: bssid,
        ssid: ssid.isEmpty ? null : ssid,
      );
    }
    return HandshakeEvent(
      text: 'Handshake completo en «$name» ($bssid)',
      kind: HandshakeEventKind.complete,
      timestamp: timestamp,
      bssid: bssid,
      ssid: ssid.isEmpty ? null : ssid,
    );
  }

  HandshakeEvent? _parseV6Capture(String line, DateTime timestamp) {
    final match = _v6Capture.firstMatch(line);
    if (match == null) return null;
    final client = normalizeBssid(match.group(2)!);
    final bssid = normalizeBssid(match.group(3)!);
    final ssidRaw = match.group(4)!.trim();
    final isKnownSsid =
        ssidRaw.isNotEmpty &&
        !ssidRaw.toUpperCase().contains('ESSID NOT RECEIVED');
    final ssid = isKnownSsid ? ssidRaw : '';
    final name = ssid.isEmpty ? '(red oculta)' : ssid;
    final source = match.group(5)!;
    final detail = match.group(6)!;
    final isPmkid = source != 'EAPOL' || detail.toUpperCase().contains('PMKID');
    // M1+M2 is enough to build an EAPOL hash, so do not wait for M3.
    final complete = detail.contains('M1M2') || detail.contains('M3M4');
    final kind = isPmkid
        ? HandshakeEventKind.pmkid
        : complete
        ? HandshakeEventKind.complete
        : HandshakeEventKind.eapol;
    final text = switch (kind) {
      HandshakeEventKind.pmkid => 'PMKID capturado en «$name» ($bssid)',
      HandshakeEventKind.complete => 'Handshake completo en «$name» ($bssid)',
      _ => 'M1+M2 en «$name» ($bssid) — reto, pendiente de confirmar',
    };
    return HandshakeEvent(
      text: text,
      kind: kind,
      timestamp: timestamp,
      bssid: bssid,
      client: client,
      ssid: ssid.isEmpty ? null : ssid,
    );
  }

  WifiAccessPoint? _parseV7Scan(String line) {
    final match = _v7Scan.firstMatch(line);
    if (match == null) return null;
    final channel = int.tryParse(match.group(1)!);
    final rssi = int.tryParse(match.group(2)!);
    final bssid = normalizeBssid(match.group(3)!);
    if (channel == null || rssi == null) return null;
    final frequency = _frequencyForChannel(channel);
    if (frequency == null) return null;
    final ssid = match.group(4)!.trim();
    return WifiAccessPoint(
      bssid: bssid,
      ssid: ssid,
      channel: channel,
      frequencyMhz: frequency,
      signalDbm: rssi,
      security: 'WPA/WPA2',
    );
  }

  WifiAccessPoint? _parseV63Scan(String line) {
    final match = _v63Scan.firstMatch(line);
    if (match == null) return null;
    final channel = int.tryParse(match.group(1)!);
    final frequency = int.tryParse(match.group(2)!);
    if (channel == null || channel <= 0 || frequency == null) return null;
    final bssid = normalizeBssid(match.group(3)!);
    final ssidRaw = match.group(4)!.trim();
    return WifiAccessPoint(
      bssid: bssid,
      ssid: ssidRaw.isEmpty ? '(red oculta)' : ssidRaw,
      channel: channel,
      frequencyMhz: frequency,
      // 6.3.x rcascan does not print RSSI; keep a neutral value so the list
      // still renders and sorts deterministically.
      signalDbm: 0,
      security: 'WPA/WPA2',
    );
  }

  WifiAccessPoint? _parseV6Scan(String line) {
    final match = _v6Scan.firstMatch(line);
    if (match == null) return null;
    final bssid = normalizeBssid(match.group(1)!);
    final frequency = int.tryParse(match.group(2)!);
    final channel = int.tryParse(match.group(3)!);
    final rssi = int.tryParse(match.group(4)!);
    if (frequency == null || channel == null || rssi == null) return null;
    if (channel <= 0) return null;
    return WifiAccessPoint(
      bssid: bssid,
      ssid: match.group(7)!.trim(),
      channel: channel,
      frequencyMhz: frequency,
      signalDbm: rssi,
      security: 'WPA/WPA2',
    );
  }

  /// Maps each `Wiphy phyN` block of `iw list` to its advertised bands.
  Map<int, Set<int>> _parseBandsByPhy(String output) {
    final byPhy = <int, Set<int>>{};
    int? current;
    for (final raw in output.split('\n')) {
      final line = _clean(raw).trimLeft();
      final phyMatch = RegExp(r'^Wiphy\s+phy(\d+)').firstMatch(line);
      if (phyMatch != null) {
        current = int.tryParse(phyMatch.group(1)!);
        if (current != null) byPhy.putIfAbsent(current, () => <int>{});
        continue;
      }
      final bandMatch = RegExp(r'^Band\s+(\d+)\s*:').firstMatch(line);
      if (bandMatch == null || current == null) continue;
      final band = int.tryParse(bandMatch.group(1)!);
      if (band != null && (band == 1 || band == 2)) {
        byPhy[current]!.add(band);
      }
    }
    return byPhy;
  }

  Set<int> _parseMonitorPhys(String output) {
    final physi = <int>{};
    int? current;
    var monitor = false;

    void flush() {
      if (current != null && monitor) physi.add(current);
    }

    for (final raw in output.split('\n')) {
      final line = _clean(raw);
      final match = RegExp(r'^Wiphy\s+phy(\d+)').firstMatch(line);
      if (match != null) {
        flush();
        current = int.tryParse(match.group(1)!);
        monitor = false;
        continue;
      }
      if (line.trim() == '* monitor') monitor = true;
    }
    flush();
    return physi;
  }

  int? _frequencyForChannel(int channel) {
    if (channel < 1) return null;
    if (channel == 14) return 2484;
    if (channel <= 13) return 2407 + channel * 5;
    if (channel <= 196) return 5000 + channel * 5;
    return null;
  }

  int? _channelForFrequency(int frequency) {
    if (frequency == 2484) return 14;
    if (frequency >= 2412 && frequency <= 2472) {
      return (frequency - 2407) ~/ 5;
    }
    if (frequency >= 5000 && frequency < 5925) {
      return (frequency - 5000) ~/ 5;
    }
    return null;
  }

  String _decodeEssid(String hex) {
    if (hex.isEmpty) return '(red oculta)';
    if (hex.length.isOdd || !_hex.hasMatch(hex)) return hex;
    final bytes = <int>[
      for (var index = 0; index < hex.length; index += 2)
        int.parse(hex.substring(index, index + 2), radix: 16),
    ];
    final text = utf8.decode(bytes, allowMalformed: true).trim();
    return text.isEmpty ? '(red oculta)' : text;
  }

  String _clean(String value) => value.replaceAll(_ansi, '').trimRight();

  String _firstLine(String output) {
    for (final line in output.split('\n')) {
      final clean = _clean(line).trim();
      if (clean.isNotEmpty) return clean;
    }
    return '';
  }
}

final class _NetworkAccumulator {
  _NetworkAccumulator({required this.bssid, required this.ssid});

  final String bssid;
  final String ssid;
  int eapol = 0;
  int pmkid = 0;
}
