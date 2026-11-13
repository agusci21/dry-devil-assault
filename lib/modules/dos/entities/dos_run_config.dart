import 'package:equatable/equatable.dart';

/// Immutable technique selection plus target and resolved parameter values.
///
/// Values are intentionally typed as [Object] because a technique mixes ints,
/// strings and bools. Builders are responsible for narrowing and validating
/// every value before producing an argv list.
final class DosRunConfig extends Equatable {
  const DosRunConfig({
    required this.techniqueId,
    required this.target,
    this.params = const {},
  });

  final String techniqueId;
  final String target;
  final Map<String, Object?> params;

  Object? param(String name) => params[name];

  int? intParam(String name) {
    final raw = params[name];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  String? stringParam(String name) {
    final raw = params[name];
    if (raw == null) return null;
    final value = raw.toString().trim();
    return value.isEmpty ? null : value;
  }

  bool boolParam(String name, {bool fallback = false}) {
    final raw = params[name];
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      return switch (raw.trim().toLowerCase()) {
        'true' || '1' || 'yes' => true,
        'false' || '0' || 'no' => false,
        _ => fallback,
      };
    }
    return fallback;
  }

  DosRunConfig copyWith({
    String? techniqueId,
    String? target,
    Map<String, Object?>? params,
  }) {
    return DosRunConfig(
      techniqueId: techniqueId ?? this.techniqueId,
      target: target ?? this.target,
      params: params ?? this.params,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'techniqueId': techniqueId,
      'target': target,
      'params': {for (final entry in params.entries) entry.key: entry.value},
    };
  }

  @override
  List<Object?> get props => [techniqueId, target, _paramsKey(params)];
}

String _paramsKey(Map<String, Object?> params) {
  final entries = params.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return entries.map((entry) => '${entry.key}=${entry.value}').join('|');
}
