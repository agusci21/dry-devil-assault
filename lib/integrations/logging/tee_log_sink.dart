import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/i_log_sink.dart';

/// Fan-out sink: writes every entry to all child sinks in order.
final class TeeLogSink implements ILogSink {
  const TeeLogSink(this._sinks);

  final List<ILogSink> _sinks;

  @override
  Future<void> write(AppLogEntry entry) async {
    for (final sink in _sinks) {
      await sink.write(entry);
    }
  }

  @override
  Future<void> flush() async {
    for (final sink in _sinks) {
      await sink.flush();
    }
  }

  @override
  Future<void> close() async {
    for (final sink in _sinks) {
      await sink.close();
    }
  }
}
