/// Pure, side-effect-free formatting helpers for UI display values.
///
/// Kept free of Flutter imports so they are trivially unit-testable.
abstract final class Format {
  static const String _degrees = '\u00B0C';

  /// Formats a temperature in Celsius, or `—` when unknown.
  static String temperature(double? celsius) {
    if (celsius == null) return '\u2014';
    return '${celsius.toStringAsFixed(1)} $_degrees';
  }

  /// Formats a byte count into a compact human-readable string (e.g. `1.0 GB`).
  static String bytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final decimals = unit == 0 ? 0 : 1;
    return '${value.toStringAsFixed(decimals)} ${units[unit]}';
  }

  /// Formats a load-average value with two decimals.
  static String load(double value) => value.toStringAsFixed(2);

  /// Formats an uptime in seconds as a compact `1d 2h 3m 4s` string.
  static String uptime(int totalSeconds) {
    if (totalSeconds < 0) return '0s';
    final days = totalSeconds ~/ 86400;
    final hours = (totalSeconds % 86400) ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    final parts = <String>[
      if (days > 0) '${days}d',
      if (hours > 0) '${hours}h',
      if (minutes > 0) '${minutes}m',
      if (seconds > 0 || (days == 0 && hours == 0 && minutes == 0))
        '${seconds}s',
    ];
    return parts.join(' ');
  }

  /// Formats a memory ratio (0..1) as a percentage with no decimals.
  static String percent(double ratio) => '${(ratio * 100).round()}%';

  /// Formats a list of IP addresses as a comma-separated string, or `—`.
  static String ipList(List<String> addresses) =>
      addresses.isEmpty ? '\u2014' : addresses.join(', ');

  /// Formats a local date/time as `YYYY-MM-DD HH:MM:SS`, or `—`.
  static String dateTime(DateTime? value) {
    if (value == null) return '\u2014';
    final local = value.toLocal();
    String two(int part) => part.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  /// Formats a local date/time as compact `dd/MM HH:mm`, or `—`.
  ///
  /// Used by rows that only need to compare recency, not the full timestamp.
  static String compactDateTime(DateTime? value) {
    if (value == null) return '\u2014';
    final local = value.toLocal();
    String two(int part) => part.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}
