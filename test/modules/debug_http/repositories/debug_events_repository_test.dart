import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_log_feed.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/debug_events_repository.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/query/read_debug_events_query.dart';

/// Broadcast feed controlled by the test: no timers, no I/O.
class _FakeLogFeed implements ILogFeed {
  _FakeLogFeed({List<AppLogEntry> backlog = const <AppLogEntry>[]})
    : _backlog = backlog;

  final List<AppLogEntry> _backlog;
  final StreamController<AppLogEntry> _controller =
      StreamController<AppLogEntry>.broadcast();

  @override
  List<AppLogEntry> get backlog => List<AppLogEntry>.unmodifiable(_backlog);

  @override
  Stream<AppLogEntry> get stream => _controller.stream;

  bool get hasListener => _controller.hasListener;

  void emit(AppLogEntry entry) => _controller.add(entry);

  Future<void> close() => _controller.close();
}

AppLogEntry buildEntry(int second) {
  return AppLogEntry(
    timestamp: DateTime.utc(2026, 1, 1, 12, 0, second),
    level: AppLogLevel.info,
    event: 'test.event',
    message: 'entry $second',
  );
}

void main() {
  group('ReadDebugEventsQuery', () {
    test('is equal by limit and since', () {
      final since = DateTime.utc(2026, 1, 1);
      final query = ReadDebugEventsQuery(limit: 2, since: since);

      expect(query, ReadDebugEventsQuery(limit: 2, since: since));
      expect(
        query.hashCode,
        ReadDebugEventsQuery(limit: 2, since: since).hashCode,
      );
      expect(query.props, <Object?>[2, since]);
      expect(query, isNot(const ReadDebugEventsQuery(limit: 3, since: null)));
      expect(
        query,
        isNot(ReadDebugEventsQuery(limit: 2, since: DateTime.utc(2026, 1, 2))),
      );
      expect(const ReadDebugEventsQuery(), const ReadDebugEventsQuery());
    });
  });

  group('DebugEventsRepository.read', () {
    final first = buildEntry(1);
    final second = buildEntry(2);
    final third = buildEntry(3);

    DebugEventsRepository repoWith(List<AppLogEntry> backlog) {
      return DebugEventsRepository(feed: _FakeLogFeed(backlog: backlog));
    }

    test('returns the whole backlog without filters', () {
      final result = repoWith(<AppLogEntry>[first, second, third])
          .read(const ReadDebugEventsQuery());

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull, <AppLogEntry>[first, second, third]);
    });

    test('returns an immutable snapshot', () {
      final entries = repoWith(<AppLogEntry>[first])
          .read(const ReadDebugEventsQuery())
          .valueOrNull!;

      expect(() => entries.add(second), throwsUnsupportedError);
    });

    test('keeps the last N entries', () {
      final result = repoWith(<AppLogEntry>[first, second, third])
          .read(const ReadDebugEventsQuery(limit: 2));

      expect(result.valueOrNull, <AppLogEntry>[second, third]);
    });

    test('returns every entry when limit exceeds the backlog', () {
      final result = repoWith(<AppLogEntry>[first, second])
          .read(const ReadDebugEventsQuery(limit: 10));

      expect(result.valueOrNull, <AppLogEntry>[first, second]);
    });

    test('returns an empty list for limit 0', () {
      final result = repoWith(<AppLogEntry>[first, second])
          .read(const ReadDebugEventsQuery(limit: 0));

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull, isEmpty);
    });

    test('treats a negative limit as invalid and returns an empty list', () {
      final result = repoWith(<AppLogEntry>[first, second])
          .read(const ReadDebugEventsQuery(limit: -1));

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull, isEmpty);
    });

    test('since is inclusive', () {
      final result = repoWith(<AppLogEntry>[first, second, third])
          .read(ReadDebugEventsQuery(since: second.timestamp));

      expect(result.valueOrNull, <AppLogEntry>[second, third]);
    });

    test('since excludes entries strictly before it', () {
      final result = repoWith(<AppLogEntry>[first, second, third]).read(
        ReadDebugEventsQuery(
          since: first.timestamp.add(const Duration(milliseconds: 500)),
        ),
      );

      expect(result.valueOrNull, <AppLogEntry>[second, third]);
    });

    test(
      'combines since and limit, keeping the last N of the filtered set',
      () {
        final result = repoWith(<AppLogEntry>[first, second, third])
            .read(ReadDebugEventsQuery(since: first.timestamp, limit: 1));

        expect(result.valueOrNull, <AppLogEntry>[third]);
      },
    );

    test('returns an empty list when since filters everything out', () {
      final result = repoWith(<AppLogEntry>[first, second]).read(
        ReadDebugEventsQuery(
          since: third.timestamp.add(const Duration(seconds: 1)),
        ),
      );

      expect(result.valueOrNull, isEmpty);
    });
  });

  group('DebugEventsRepository.watch', () {
    test('forwards feed events and propagates the stream close', () async {
      final feed = _FakeLogFeed();
      final repo = DebugEventsRepository(feed: feed);
      final received = <AppLogEntry>[];
      final closed = Completer<void>();

      final subscription = repo.watch().listen(
        received.add,
        onDone: closed.complete,
      );

      final first = buildEntry(1);
      final second = buildEntry(2);
      feed.emit(first);
      feed.emit(second);
      await pumpEventQueue();
      expect(received, <AppLogEntry>[first, second]);

      await feed.close();
      await closed.future;
      expect(closed.isCompleted, isTrue);

      await subscription.cancel();
    });

    test('is broadcast: every subscriber receives the same entries', () async {
      final feed = _FakeLogFeed();
      final repo = DebugEventsRepository(feed: feed);
      final firstReceived = <AppLogEntry>[];
      final secondReceived = <AppLogEntry>[];

      final firstSubscription = repo.watch().listen(firstReceived.add);
      final secondSubscription = repo.watch().listen(secondReceived.add);

      final entry = buildEntry(1);
      feed.emit(entry);
      await pumpEventQueue();

      expect(firstReceived, <AppLogEntry>[entry]);
      expect(secondReceived, <AppLogEntry>[entry]);

      await firstSubscription.cancel();
      await secondSubscription.cancel();
      await feed.close();
    });

    test('cancelling removes the listener', () async {
      final feed = _FakeLogFeed();
      final repo = DebugEventsRepository(feed: feed);
      final received = <AppLogEntry>[];

      final subscription = repo.watch().listen(received.add);
      expect(feed.hasListener, isTrue);

      await subscription.cancel();
      expect(feed.hasListener, isFalse);

      feed.emit(buildEntry(1));
      await pumpEventQueue();
      expect(received, isEmpty);

      await feed.close();
    });
  });
}
