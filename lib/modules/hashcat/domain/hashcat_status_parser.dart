import 'dart:convert';

import 'package:equatable/equatable.dart';

/// Instantánea normalizada de una línea de estado de hashcat.
final class HashcatStatusSnapshot extends Equatable {
  const HashcatStatusSnapshot({
    this.status,
    this.progressDone = 0,
    this.progressTotal = 0,
    this.recoveredHashes = 0,
    this.totalHashes = 0,
    this.speedHps,
    this.etaSeconds,
    this.estimatedStop,
  });

  /// Estado textual (`Running`, `Exhausted`, `Cracked`, …).
  final String? status;
  final int progressDone;
  final int progressTotal;
  final int recoveredHashes;
  final int totalHashes;

  /// Velocidad en hashes por segundo (H/s), si hashcat la informa.
  final double? speedHps;

  /// Segundos restantes estimados, si se pueden derivar.
  final int? etaSeconds;

  /// Texto o timestamp ISO del fin estimado.
  final String? estimatedStop;

  /// Progreso acotado a `0..1`; `0` si no hay total conocido.
  double get fraction {
    if (progressTotal <= 0) return 0;
    return (progressDone / progressTotal).clamp(0.0, 1.0).toDouble();
  }

  @override
  List<Object?> get props => [
    status,
    progressDone,
    progressTotal,
    recoveredHashes,
    totalHashes,
    speedHps,
    etaSeconds,
    estimatedStop,
  ];
}

/// Parser de las líneas de estado de hashcat (texto o JSON).
///
/// Devuelve `null` cuando la línea no aporta datos. Nunca lanza.
abstract final class HashcatStatusParser {
  static final RegExp _progress = RegExp(
    r'^Progress\.+:\s*(\d+)\s*/\s*(\d+)',
    caseSensitive: false,
  );
  static final RegExp _recovered = RegExp(
    r'^Recovered\.+:\s*(\d+)\s*/\s*(\d+)',
    caseSensitive: false,
  );
  static final RegExp _status = RegExp(
    r'^Status\.+:\s*(.+)$',
    caseSensitive: false,
  );
  static final RegExp _estimated = RegExp(
    r'^Time\.Estimated\.+:\s*(.+)$',
    caseSensitive: false,
  );
  static final RegExp _eta = RegExp(
    r'\((\d+)\s*secs?\)',
    caseSensitive: false,
  );
  static final RegExp _speed = RegExp(
    r'([\d.]+)\s*([kKmMgGtT]?)H/s',
    caseSensitive: false,
  );

  static HashcatStatusSnapshot? parseLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('{')) return _parseJson(trimmed);
    return _parseText(trimmed);
  }

  static HashcatStatusSnapshot? _parseJson(String line) {
    Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return null;
    }
    final map = <String, Object?>{
      for (final entry in (decoded as Map).entries) '${entry.key}': entry.value,
    };

    String? status;
    final rawStatus = map['status'];
    if (rawStatus is String && rawStatus.trim().isNotEmpty) {
      status = rawStatus.trim();
    } else if (rawStatus is num) {
      status = rawStatus.toString();
    }

    var progressDone = 0;
    var progressTotal = 0;
    final rawProgress = map['progress'];
    if (rawProgress is List && rawProgress.isNotEmpty) {
      progressDone = _asInt(rawProgress.first) ?? 0;
      if (rawProgress.length > 1) {
        progressTotal = _asInt(rawProgress[1]) ?? 0;
      }
    }

    var recoveredHashes = 0;
    var totalHashes = 0;
    var recoveredFound = false;
    final rawRecovered = map['recovered_hashes'];
    if (rawRecovered is List && rawRecovered.isNotEmpty) {
      recoveredFound = true;
      recoveredHashes = _asInt(rawRecovered.first) ?? 0;
      if (rawRecovered.length > 1) {
        totalHashes = _asInt(rawRecovered[1]) ?? 0;
      }
    } else if (_asInt(rawRecovered) != null) {
      recoveredFound = true;
      recoveredHashes = _asInt(rawRecovered)!;
    }
    if (totalHashes <= 0) {
      totalHashes =
          _listTotal(map['recovered_salts']) ??
          _listTotal(map['recovered_digests']) ??
          _listTotal(map['digests']) ??
          0;
    }

    final speed =
        _asDouble(map['speed']) ?? _firstNumber(map['speed_monitor']);
    final etaSeconds = _asInt(map['eta']) ?? _asInt(map['time_estimated']);

    String? estimatedStop;
    final rawStop = map['estimated_stop'];
    if (rawStop is num && rawStop > 0) {
      estimatedStop = DateTime.fromMillisecondsSinceEpoch(
        (rawStop * 1000).round(),
        isUtc: true,
      ).toIso8601String();
    } else if (rawStop is String &&
        rawStop.trim().isNotEmpty &&
        rawStop.trim() != '--') {
      estimatedStop = rawStop.trim();
    }

    final hasData =
        status != null ||
        rawProgress is List ||
        recoveredFound ||
        speed != null ||
        etaSeconds != null ||
        estimatedStop != null;
    if (!hasData) return null;

    return HashcatStatusSnapshot(
      status: status,
      progressDone: progressDone,
      progressTotal: progressTotal,
      recoveredHashes: recoveredHashes,
      totalHashes: totalHashes,
      speedHps: speed,
      etaSeconds: etaSeconds,
      estimatedStop: estimatedStop,
    );
  }

  static HashcatStatusSnapshot? _parseText(String line) {
    String? status;
    var progressDone = 0;
    var progressTotal = 0;
    var recoveredHashes = 0;
    var totalHashes = 0;
    double? speed;
    int? etaSeconds;
    String? estimatedStop;
    var hasData = false;

    final statusMatch = _status.firstMatch(line);
    if (statusMatch != null) {
      status = statusMatch.group(1)!.trim();
      hasData = true;
    }

    final progressMatch = _progress.firstMatch(line);
    if (progressMatch != null) {
      progressDone = int.parse(progressMatch.group(1)!);
      progressTotal = int.parse(progressMatch.group(2)!);
      hasData = true;
    }

    final recoveredMatch = _recovered.firstMatch(line);
    if (recoveredMatch != null) {
      recoveredHashes = int.parse(recoveredMatch.group(1)!);
      totalHashes = int.parse(recoveredMatch.group(2)!);
      hasData = true;
    }

    if (line.toLowerCase().startsWith('speed')) {
      speed = _parseSpeed(line);
      if (speed != null) hasData = true;
    }

    final estimatedMatch = _estimated.firstMatch(line);
    if (estimatedMatch != null) {
      final value = estimatedMatch.group(1)!.trim();
      if (value.isNotEmpty && value != '--') estimatedStop = value;
      final etaMatch = _eta.firstMatch(value);
      if (etaMatch != null) etaSeconds = int.parse(etaMatch.group(1)!);
      hasData = true;
    }

    if (!hasData) return null;
    return HashcatStatusSnapshot(
      status: status,
      progressDone: progressDone,
      progressTotal: progressTotal,
      recoveredHashes: recoveredHashes,
      totalHashes: totalHashes,
      speedHps: speed,
      etaSeconds: etaSeconds,
      estimatedStop: estimatedStop,
    );
  }

  static double? _parseSpeed(String line) {
    final match = _speed.firstMatch(line);
    if (match == null) return null;
    final value = double.tryParse(match.group(1)!);
    if (value == null) return null;
    final unit = match.group(2)!.toUpperCase();
    final multiplier = switch (unit) {
      'K' => 1e3,
      'M' => 1e6,
      'G' => 1e9,
      'T' => 1e12,
      _ => 1.0,
    };
    return value * multiplier;
  }

  static int? _asInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  static double? _asDouble(Object? raw) {
    if (raw is double) return raw;
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim());
    return null;
  }

  static int? _listTotal(Object? raw) {
    if (raw is List && raw.length > 1) return _asInt(raw[1]);
    return null;
  }

  static double? _firstNumber(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is List) {
      for (final item in raw) {
        final value = _firstNumber(item);
        if (value != null) return value;
      }
    }
    if (raw is Map) {
      for (final item in raw.values) {
        final value = _firstNumber(item);
        if (value != null) return value;
      }
    }
    return null;
  }
}
