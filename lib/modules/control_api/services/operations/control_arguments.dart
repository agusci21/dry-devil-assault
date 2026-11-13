import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';

/// Typed, non-throwing view over the raw `execute.arguments` map.
///
/// Every accessor returns a [Result]; a missing or mistyped value becomes an
/// [InvalidOperation] whose code is `invalid_argument:<name>`. The argument
/// name is the detail the client can act on, so callers never see raw values.
final class ControlArguments {
  const ControlArguments(this._values);

  final Map<String, dynamic> _values;

  /// Whether the client explicitly sent [name].
  bool contains(String name) => _values.containsKey(name);

  /// Returns [name] as a string, or [fallback] when it is absent.
  Result<String> string(String name, {String? fallback}) {
    final value = _values[name];
    if (value == null) {
      return fallback == null ? Failure(_invalid(name)) : Success(fallback);
    }
    if (value is String) return Success(value);
    return Failure(_invalid(name));
  }

  /// Returns [name] as an integer within `[min, max]`, or [fallback] when it
  /// is absent.
  Result<int> integer(String name, {int? fallback, int? min, int? max}) {
    final value = _values[name];
    final parsed = switch (value) {
      null => fallback,
      int number => number,
      _ => null,
    };
    if (parsed == null) return Failure(_invalid(name));
    if (min != null && parsed < min) return Failure(_invalid(name));
    if (max != null && parsed > max) return Failure(_invalid(name));
    return Success(parsed);
  }

  /// Returns [name] as a boolean, or [fallback] when it is absent.
  Result<bool> boolean(String name, {bool fallback = false}) {
    final value = _values[name];
    if (value == null) return Success(fallback);
    if (value is bool) return Success(value);
    return Failure(_invalid(name));
  }

  InvalidOperation _invalid(String name) {
    return InvalidOperation('invalid_argument:$name');
  }
}
