import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/wireless/entities/monitor_mode_lease.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_lease_store.dart';
import 'package:dry_devil/integrations/wireless/monitor_mode_manager.dart';
import 'package:dry_devil/integrations/wireless/query/enable_monitor_mode_query.dart';
import 'package:dry_devil/integrations/wireless/query/restore_monitor_mode_query.dart';

final DateTime _now = DateTime.utc(2026, 11, 16, 12);

final MonitorModeLease _ownedLease = MonitorModeLease(
  baseInterface: 'wlan0',
  monitorInterface: 'wlan0mon',
  owned: true,
  alreadyMonitor: false,
  createdAt: _now,
);

MonitorModeLease _ownedLeaseWithOwner(int ownerPid) => MonitorModeLease(
  baseInterface: 'wlan0',
  monitorInterface: 'wlan0mon',
  owned: true,
  alreadyMonitor: false,
  createdAt: _now,
  ownerPid: ownerPid,
);

void main() {
  test(
    'enable returns a non-owned lease when the iface is already monitor',
    () async {
      final store = _MemoryLeaseStore();
      final runner = _FakeProcessRunner((executable, arguments) {
        if (_call(executable, arguments) == 'iw dev wlan0 info') {
          return _ok('Interface wlan0\n\ttype monitor\n');
        }
        return _fail();
      });

      final result = await _manager(
        runner,
        store,
      ).enable(const EnableMonitorModeQuery(interfaceName: 'wlan0'));

      final lease = result.valueOrNull!;
      expect(lease.owned, isFalse);
      expect(lease.alreadyMonitor, isTrue);
      expect(lease.baseInterface, 'wlan0');
      expect(lease.monitorInterface, 'wlan0');
      expect(lease.createdAt, _now);
      expect(lease.ownerPid, isNull);
      expect(store.lease, isNull);
      expect(store.writes, 0);
      expect(runner.calls, <String>['iw dev wlan0 info']);
    },
  );

  test('enable creates and persists an owned lease', () async {
    final store = _MemoryLeaseStore();
    var monitorCreated = false;
    final runner = _FakeProcessRunner((executable, arguments) {
      final call = _call(executable, arguments);
      if (call == 'iw dev wlan0 info') {
        return _ok('Interface wlan0\n\ttype managed\n');
      }
      if (call == 'iw dev wlan0mon info') {
        return monitorCreated
            ? _ok('Interface wlan0mon\n\ttype monitor\n')
            : _fail('No such device');
      }
      if (call == 'iw dev') {
        return _ok('phy#0\n\tInterface wlan0\n\t\ttype managed\n');
      }
      if (call == 'airmon-ng start wlan0') {
        monitorCreated = true;
        return _ok(
          'phy0\twlan0\t...\n'
          '\t\t(mac80211 monitor mode vif enabled for '
          '[phy0]wlan0 on [phy0]wlan0mon)\n',
        );
      }
      return _ok();
    });

    final result = await _manager(
      runner,
      store,
    ).enable(const EnableMonitorModeQuery(interfaceName: 'wlan0'));

    final lease = result.valueOrNull!;
    expect(lease.owned, isTrue);
    expect(lease.alreadyMonitor, isFalse);
    expect(lease.baseInterface, 'wlan0');
    expect(lease.monitorInterface, 'wlan0mon');
    expect(lease.createdAt, _now);
    expect(lease.ownerPid, pid);
    expect(store.lease, lease);
    expect(store.writes, 1);
    _expectOrdered(runner.calls, <String>[
      'nmcli device disconnect wlan0',
      'systemctl stop NetworkManager',
      'systemctl stop wpa_supplicant',
      'airmon-ng check kill',
      'airmon-ng start wlan0',
      'iw dev wlan0mon info',
    ]);
  });

  test('enable reuses a live owned lease without running airmon-ng', () async {
    final store = _MemoryLeaseStore()..lease = _ownedLease;
    final runner = _FakeProcessRunner((executable, arguments) {
      if (_call(executable, arguments) == 'iw dev wlan0mon info') {
        return _ok('Interface wlan0mon\n\ttype monitor\n');
      }
      return _fail();
    });

    final result = await _manager(
      runner,
      store,
    ).enable(const EnableMonitorModeQuery(interfaceName: 'wlan0'));

    expect(result.valueOrNull, _ownedLease);
    expect(store.lease, _ownedLease);
    expect(runner.calls, <String>['iw dev wlan0mon info']);
  });

  test(
    'enable cleans up and fails when airmon-ng cannot create a monitor',
    () async {
      final store = _MemoryLeaseStore();
      final runner = _FakeProcessRunner((executable, arguments) {
        final call = _call(executable, arguments);
        if (call == 'iw dev wlan0 info') {
          return _ok('Interface wlan0\n\ttype managed\n');
        }
        if (call == 'iw dev wlan0mon info') return _fail('No such device');
        if (call == 'iw dev') {
          return _ok('phy#0\n\tInterface wlan0\n\t\ttype managed\n');
        }
        if (call == 'airmon-ng start wlan0') return _fail('EOPNOTSUPP');
        return _ok();
      });

      final result = await _manager(
        runner,
        store,
      ).enable(const EnableMonitorModeQuery(interfaceName: 'wlan0'));

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, MonitorModeManager.enableFailedCode);
      expect(store.lease, isNull);
      expect(store.writes, 0);
      expect(runner.calls, contains('airmon-ng stop wlan0mon'));
      expect(runner.calls, contains('iw dev wlan0 set type managed'));
      expect(runner.calls, contains('systemctl start NetworkManager'));
      expect(runner.calls, contains('nmcli device connect wlan0'));
    },
  );

  test('restore tears down an owned lease and restarts networking', () async {
    final store = _MemoryLeaseStore()..lease = _ownedLease;
    final runner = _FakeProcessRunner((_, _) => _ok());

    final result = await _manager(
      runner,
      store,
    ).restore(RestoreMonitorModeQuery.fromLease(_ownedLease));

    final value = result.valueOrNull!;
    expect(value.restored, isTrue);
    expect(value.isComplete, isTrue);
    expect(value.monitorInterface, 'wlan0mon');
    expect(store.lease, isNull);
    expect(runner.calls, <String>[
      'airmon-ng stop wlan0mon',
      'iw dev wlan0mon del',
      'ip link set wlan0 down',
      'iw dev wlan0 set type managed',
      'ip link set wlan0 up',
      'systemctl start NetworkManager',
      'systemctl start wpa_supplicant',
      'systemctl start avahi-daemon',
      'nmcli device set wlan0 managed yes',
      'nmcli device connect wlan0',
    ]);
  });

  test('restore never touches a monitor the manager did not create', () async {
    final runner = _FakeProcessRunner((_, _) => _ok());
    final store = _MemoryLeaseStore();

    final result = await _manager(runner, store).restore(
      const RestoreMonitorModeQuery(
        baseInterface: 'wlan0',
        monitorInterface: 'wlan0mon',
      ),
    );

    expect(result.valueOrNull!.restored, isFalse);
    expect(result.valueOrNull!.isComplete, isTrue);
    expect(runner.calls, isEmpty);
  });

  test('restore keeps going and aggregates command failures', () async {
    final store = _MemoryLeaseStore()..lease = _ownedLease;
    final runner = _FakeProcessRunner((executable, arguments) {
      final call = _call(executable, arguments);
      if (call == 'ip link set wlan0 down') return _fail('link busy');
      if (call == 'systemctl start NetworkManager') return _fail('unit failed');
      return _ok();
    });

    final result = await _manager(
      runner,
      store,
    ).restore(RestoreMonitorModeQuery.fromLease(_ownedLease));

    expect(result.isFailure, isTrue);
    final error = result.errorOrNull!;
    expect(error.code, MonitorModeManager.restoreIncompleteCode);
    expect(error.message, contains('ip_link_down'));
    expect(error.message, contains('start_network_manager'));
    // A partial restore keeps the lease so the next boot retries it; clearing
    // it would forget an interface still in monitor mode.
    expect(store.lease, _ownedLease);
    expect(runner.calls, contains('nmcli device connect wlan0'));
  });

  test(
    'load and recover use the persisted lease without auto-restoring',
    () async {
      final store = _MemoryLeaseStore()..lease = _ownedLease;
      final runner = _FakeProcessRunner((_, _) => _ok());
      final manager = _manager(runner, store);

      expect(runner.calls, isEmpty);

      final loaded = await manager.loadLease();
      expect(loaded.valueOrNull, _ownedLease);
      expect(runner.calls, isEmpty);

      final recovered = await manager.recoverStaleLease();
      expect(recovered.valueOrNull, isNotNull);
      expect(recovered.valueOrNull!.restored, isTrue);
      expect(store.lease, isNull);
      expect(runner.calls.first, 'airmon-ng stop wlan0mon');
    },
  );

  test('recover restores an owned lease whose owner process is gone', () async {
    final store = _MemoryLeaseStore()..lease = _ownedLeaseWithOwner(424242);
    final runner = _FakeProcessRunner((_, _) => _ok());

    final recovered = await _manager(
      runner,
      store,
      isProcessAlive: (_) => false,
    ).recoverStaleLease();

    expect(recovered.valueOrNull, isNotNull);
    expect(recovered.valueOrNull!.restored, isTrue);
    expect(store.lease, isNull);
    expect(runner.calls.first, 'airmon-ng stop wlan0mon');
  });

  test('recover keeps a lease owned by a live foreign process', () async {
    final lease = _ownedLeaseWithOwner(424242);
    final store = _MemoryLeaseStore()..lease = lease;
    final runner = _FakeProcessRunner((_, _) => _ok());

    final recovered = await _manager(
      runner,
      store,
      isProcessAlive: (_) => true,
    ).recoverStaleLease();

    expect(recovered.isSuccess, isTrue);
    expect(recovered.valueOrNull, isNull);
    expect(store.lease, lease);
    expect(runner.calls, isEmpty);
  });

  test('recover restores a lease owned by the current process', () async {
    final lease = _ownedLeaseWithOwner(pid);
    final store = _MemoryLeaseStore()..lease = lease;
    final runner = _FakeProcessRunner((_, _) => _ok());

    final recovered = await _manager(
      runner,
      store,
      isProcessAlive: (_) => true,
    ).recoverStaleLease();

    expect(recovered.valueOrNull!.restored, isTrue);
    expect(store.lease, isNull);
  });

  test('lease json keeps ownerPid and tolerates old documents', () {
    final lease = _ownedLeaseWithOwner(42);

    expect(MonitorModeLease.fromJson(lease.toJson()), lease);

    final legacy = lease.toJson()..remove('ownerPid');
    expect(MonitorModeLease.fromJson(legacy)?.ownerPid, isNull);
  });
}

MonitorModeManager _manager(
  _FakeProcessRunner runner,
  _MemoryLeaseStore store, {
  bool Function(int pid)? isProcessAlive,
}) {
  return MonitorModeManager(
    processRunner: runner,
    leaseStore: store,
    clock: () => _now,
    isProcessAlive: isProcessAlive,
  );
}

CommandResult _ok([String stdout = '']) {
  return CommandResult(exitCode: 0, stdout: stdout, stderr: '');
}

CommandResult _fail([String stderr = 'boom']) {
  return CommandResult(exitCode: 1, stdout: '', stderr: stderr);
}

String _call(String executable, List<String> arguments) {
  return '$executable ${arguments.join(' ')}';
}

void _expectOrdered(List<String> calls, List<String> expected) {
  var index = 0;
  for (final call in calls) {
    if (index < expected.length && call == expected[index]) index++;
  }
  expect(
    index,
    expected.length,
    reason: 'faltan llamadas ordenadas: ${expected.sublist(index)}',
  );
}

final class _FakeProcessRunner implements IProcessRunner {
  _FakeProcessRunner(this.handler);

  final CommandResult Function(String executable, List<String> arguments)
  handler;
  final List<String> calls = <String>[];

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    calls.add(_call(executable, arguments));
    return handler(executable, arguments);
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) {
    throw UnimplementedError();
  }
}

final class _MemoryLeaseStore implements IMonitorModeLeaseStore {
  MonitorModeLease? lease;
  int writes = 0;

  @override
  Future<MonitorModeLease?> read() async => lease;

  @override
  Future<void> write(MonitorModeLease value) async {
    lease = value;
    writes++;
  }

  @override
  Future<void> clear() async {
    lease = null;
  }
}
