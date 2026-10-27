import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/integrations/logging/in_memory_log_sink.dart';

AppLogEntry _entry(String event) => AppLogEntry(
  timestamp: DateTime.utc(2026, 10, 26),
  level: AppLogLevel.info,
  event: event,
  message: 'mensaje $event',
);

List<String> _events(Iterable<AppLogEntry> entries) =>
    entries.map((entry) => entry.event).toList();

void main() {
  test('keeps insertion order and trims the ring buffer', () async {
    final sink = InMemoryLogSink(maxBacklog: 3);

    for (final event in ['e1', 'e2', 'e3', 'e4', 'e5']) {
      await sink.write(_entry(event));
    }

    expect(_events(sink.backlog), ['e3', 'e4', 'e5']);

    await sink.close();
  });

  test('defaults to 500 entries', () async {
    final sink = InMemoryLogSink();
    final maxBacklog = InMemoryLogSink.defaultMaxBacklog;

    for (var index = 0; index <= maxBacklog; index++) {
      await sink.write(_entry('e$index'));
    }

    expect(sink.backlog, hasLength(maxBacklog));
    expect(sink.backlog.first.event, 'e1');
    expect(sink.backlog.last.event, 'e$maxBacklog');

    await sink.close();
  });

  test('rejects a non-positive maxBacklog', () {
    expect(() => InMemoryLogSink(maxBacklog: 0), throwsArgumentError);
    expect(() => InMemoryLogSink(maxBacklog: -1), throwsArgumentError);
  });

  test('broadcasts the same entry to two listeners', () async {
    final sink = InMemoryLogSink();
    final first = <AppLogEntry>[];
    final second = <AppLogEntry>[];
    final firstSubscription = sink.stream.listen(first.add);
    final secondSubscription = sink.stream.listen(second.add);
    final entry = _entry('app.ready');

    await sink.write(entry);
    await pumpEventQueue();

    expect(first, [entry]);
    expect(second, [entry]);

    await firstSubscription.cancel();
    await secondSubscription.cancel();
    await sink.close();
  });

  test('keeps writing after a listener cancels', () async {
    final sink = InMemoryLogSink();
    final cancelled = <AppLogEntry>[];
    final active = <AppLogEntry>[];
    final cancelledSubscription = sink.stream.listen(cancelled.add);
    final activeSubscription = sink.stream.listen(active.add);

    await sink.write(_entry('before'));
    await pumpEventQueue();
    await cancelledSubscription.cancel();

    await sink.write(_entry('after'));
    await pumpEventQueue();

    expect(_events(cancelled), ['before']);
    expect(_events(active), ['before', 'after']);
    expect(_events(sink.backlog), ['before', 'after']);

    await activeSubscription.cancel();
    await sink.close();
  });

  test('ignores writes after close', () async {
    final sink = InMemoryLogSink();
    await sink.write(_entry('kept'));
    await sink.close();

    final received = <AppLogEntry>[];
    final subscription = sink.stream.listen(received.add);

    await sink.write(_entry('dropped'));
    await pumpEventQueue();
    await subscription.cancel();

    expect(received, isEmpty);
    expect(_events(sink.backlog), ['kept']);
  });

  test('close is idempotent and flush completes', () async {
    final sink = InMemoryLogSink();
    await sink.write(_entry('app.ready'));

    await expectLater(sink.flush(), completes);
    await sink.close();
    await expectLater(sink.close(), completes);
    await expectLater(sink.flush(), completes);

    expect(_events(sink.backlog), ['app.ready']);
  });

  test('backlog is an immutable snapshot', () async {
    final sink = InMemoryLogSink();
    await sink.write(_entry('first'));

    final snapshot = sink.backlog;
    await sink.write(_entry('second'));

    expect(_events(snapshot), ['first']);
    expect(_events(sink.backlog), ['first', 'second']);
    expect(snapshot, isNot(same(sink.backlog)));
    expect(() => snapshot.add(_entry('third')), throwsUnsupportedError);

    await sink.close();
  });
}
