import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/services/command_builder/resource_exhaustion_argv_builder.dart';

const _builder = ResourceExhaustionArgvBuilder();

DosRunConfig _config(
  String techniqueId, {
  String target = '192.168.1.10',
  Map<String, Object?> params = const {},
}) {
  return DosRunConfig(techniqueId: techniqueId, target: target, params: params);
}

List<String> _argv(DosRunConfig config) {
  final result = _builder.build(config);
  expect(result, isA<Success<List<String>>>());
  return (result as Success<List<String>>).value;
}

void _expectInvalid(DosRunConfig config, String field) {
  final result = _builder.build(config);
  expect(result, isA<Failure<List<String>>>());
  final error = (result as Failure<List<String>>).error;
  expect(error, isA<InvalidOperation>());
  expect(error.code, 'dos_invalid_$field');
}

void main() {
  group('ResourceExhaustionArgvBuilder argv exacto', () {
    test('dhcp_starvation usa yersinia sin target', () {
      final argv = _argv(
        _config(
          'dhcp_starvation',
          target: '',
          params: const {'interface': 'eth0'},
        ),
      );
      expect(argv, ['yersinia', 'dhcp', '-attack', '1', '-interface', 'eth0']);
    });

    test('arp_flood usa arping con count e interval', () {
      final argv = _argv(
        _config(
          'arp_flood',
          params: const {'interface': 'eth0', 'count': 250, 'interval': 5},
        ),
      );
      expect(argv, [
        'arping',
        '-U',
        '-q',
        '-c',
        '250',
        '-i',
        '5',
        '-I',
        'eth0',
        '192.168.1.10',
      ]);
    });

    test('mac_flood usa macof sin target', () {
      final argv = _argv(
        _config(
          'mac_flood',
          target: '',
          params: const {'interface': 'wlan0', 'count': 4096},
        ),
      );
      expect(argv, ['macof', '-i', 'wlan0', '-n', '4096']);
    });

    test('tcp_exhaustion usa nping --tcp-connect', () {
      final argv = _argv(
        _config(
          'tcp_exhaustion',
          params: const {'port': 443, 'rate': 250, 'count': 1000},
        ),
      );
      expect(argv, [
        'nping',
        '--tcp-connect',
        '-p',
        '443',
        '--rate',
        '250',
        '-c',
        '1000',
        '192.168.1.10',
      ]);
    });

    test('técnica desconocida falla sin lanzar', () {
      _expectInvalid(_config('unknown'), 'technique');
    });
  });

  group('ResourceExhaustionArgvBuilder defaults del catálogo', () {
    test('dhcp_starvation solo exige interface', () {
      final argv = _argv(
        _config(
          'dhcp_starvation',
          target: '',
          params: const {'interface': 'eth0'},
        ),
      );
      expect(argv, ['yersinia', 'dhcp', '-attack', '1', '-interface', 'eth0']);
    });

    test('arp_flood usa count 100 e interval 1', () {
      final argv = _argv(
        _config('arp_flood', params: const {'interface': 'eth0'}),
      );
      expect(argv, [
        'arping',
        '-U',
        '-q',
        '-c',
        '100',
        '-i',
        '1',
        '-I',
        'eth0',
        '192.168.1.10',
      ]);
    });

    test('mac_flood usa count 1000', () {
      final argv = _argv(
        _config('mac_flood', target: '', params: const {'interface': 'eth0'}),
      );
      expect(argv, ['macof', '-i', 'eth0', '-n', '1000']);
    });

    test('tcp_exhaustion usa port 80, rate 100 y count 100', () {
      final argv = _argv(_config('tcp_exhaustion'));
      expect(argv, [
        'nping',
        '--tcp-connect',
        '-p',
        '80',
        '--rate',
        '100',
        '-c',
        '100',
        '192.168.1.10',
      ]);
    });
  });

  group('ResourceExhaustionArgvBuilder target e interface', () {
    test('dhcp_starvation y mac_flood no requieren target', () {
      expect(
        _argv(
          _config(
            'dhcp_starvation',
            target: '',
            params: const {'interface': 'eth0'},
          ),
        ),
        isNotEmpty,
      );
      expect(
        _argv(
          _config('mac_flood', target: '', params: const {'interface': 'eth0'}),
        ),
        isNotEmpty,
      );
    });

    test('dhcp_starvation sin interface falla', () {
      _expectInvalid(_config('dhcp_starvation', target: ''), 'interface');
    });

    test('dhcp_starvation con interface inválida falla', () {
      _expectInvalid(
        _config(
          'dhcp_starvation',
          target: '',
          params: const {'interface': 'bad iface'},
        ),
        'interface',
      );
    });

    test('arp_flood sin interface falla', () {
      _expectInvalid(_config('arp_flood'), 'interface');
    });

    test('arp_flood con interface inválida falla', () {
      _expectInvalid(
        _config('arp_flood', params: const {'interface': 'bad!iface'}),
        'interface',
      );
    });

    test('mac_flood sin interface falla', () {
      _expectInvalid(_config('mac_flood', target: ''), 'interface');
    });

    test('arp_flood sin target falla', () {
      _expectInvalid(
        _config('arp_flood', target: '', params: const {'interface': 'eth0'}),
        'target',
      );
    });

    test('arp_flood con target inválido falla', () {
      _expectInvalid(
        _config(
          'arp_flood',
          target: 'not a host!',
          params: const {'interface': 'eth0'},
        ),
        'target',
      );
    });

    test('tcp_exhaustion sin target falla', () {
      _expectInvalid(_config('tcp_exhaustion', target: ''), 'target');
    });

    test('tcp_exhaustion con target inválido falla', () {
      _expectInvalid(
        _config('tcp_exhaustion', target: 'bad_target!'),
        'target',
      );
    });
  });

  group('ResourceExhaustionArgvBuilder rangos de arp_flood', () {
    test('count acepta 1 y 1_000_000', () {
      expect(
        _argv(
          _config('arp_flood', params: const {'interface': 'eth0', 'count': 1}),
        ).sublist(3, 5),
        ['-c', '1'],
      );
      expect(
        _argv(
          _config(
            'arp_flood',
            params: const {'interface': 'eth0', 'count': 1000000},
          ),
        ).sublist(3, 5),
        ['-c', '1000000'],
      );
    });

    test('count fuera de rango falla', () {
      _expectInvalid(
        _config('arp_flood', params: const {'interface': 'eth0', 'count': 0}),
        'count',
      );
      _expectInvalid(
        _config(
          'arp_flood',
          params: const {'interface': 'eth0', 'count': 1000001},
        ),
        'count',
      );
      _expectInvalid(
        _config(
          'arp_flood',
          params: const {'interface': 'eth0', 'count': 'abc'},
        ),
        'count',
      );
    });

    test('interval acepta 1 y 60', () {
      expect(
        _argv(
          _config(
            'arp_flood',
            params: const {'interface': 'eth0', 'interval': 1},
          ),
        ).sublist(5, 7),
        ['-i', '1'],
      );
      expect(
        _argv(
          _config(
            'arp_flood',
            params: const {'interface': 'eth0', 'interval': 60},
          ),
        ).sublist(5, 7),
        ['-i', '60'],
      );
    });

    test('interval fuera de rango falla', () {
      _expectInvalid(
        _config(
          'arp_flood',
          params: const {'interface': 'eth0', 'interval': 0},
        ),
        'interval',
      );
      _expectInvalid(
        _config(
          'arp_flood',
          params: const {'interface': 'eth0', 'interval': 61},
        ),
        'interval',
      );
      _expectInvalid(
        _config(
          'arp_flood',
          params: const {'interface': 'eth0', 'interval': 'abc'},
        ),
        'interval',
      );
    });
  });

  group('ResourceExhaustionArgvBuilder rangos de mac_flood', () {
    test('count acepta 1 y 1_000_000', () {
      expect(
        _argv(
          _config(
            'mac_flood',
            target: '',
            params: const {'interface': 'eth0', 'count': 1},
          ),
        ).sublist(3, 5),
        ['-n', '1'],
      );
      expect(
        _argv(
          _config(
            'mac_flood',
            target: '',
            params: const {'interface': 'eth0', 'count': 1000000},
          ),
        ).sublist(3, 5),
        ['-n', '1000000'],
      );
    });

    test('count fuera de rango falla', () {
      _expectInvalid(
        _config(
          'mac_flood',
          target: '',
          params: const {'interface': 'eth0', 'count': 0},
        ),
        'count',
      );
      _expectInvalid(
        _config(
          'mac_flood',
          target: '',
          params: const {'interface': 'eth0', 'count': 1000001},
        ),
        'count',
      );
      _expectInvalid(
        _config(
          'mac_flood',
          target: '',
          params: const {'interface': 'eth0', 'count': 'abc'},
        ),
        'count',
      );
    });
  });

  group('ResourceExhaustionArgvBuilder rangos de tcp_exhaustion', () {
    test('port acepta 1 y 65535', () {
      final low = _argv(_config('tcp_exhaustion', params: const {'port': 1}));
      expect(low.sublist(2, 4), ['-p', '1']);

      final high = _argv(
        _config('tcp_exhaustion', params: const {'port': 65535}),
      );
      expect(high.sublist(2, 4), ['-p', '65535']);
    });

    test('port fuera de rango o no parseable falla', () {
      _expectInvalid(
        _config('tcp_exhaustion', params: const {'port': 0}),
        'port',
      );
      _expectInvalid(
        _config('tcp_exhaustion', params: const {'port': 65536}),
        'port',
      );
      _expectInvalid(
        _config('tcp_exhaustion', params: const {'port': 'abc'}),
        'port',
      );
    });

    test('rate acepta 1 y 1_000_000', () {
      final low = _argv(_config('tcp_exhaustion', params: const {'rate': 1}));
      expect(low.sublist(4, 6), ['--rate', '1']);

      final high = _argv(
        _config('tcp_exhaustion', params: const {'rate': 1000000}),
      );
      expect(high.sublist(4, 6), ['--rate', '1000000']);
    });

    test('rate fuera de rango o no parseable falla', () {
      _expectInvalid(
        _config('tcp_exhaustion', params: const {'rate': 0}),
        'rate',
      );
      _expectInvalid(
        _config('tcp_exhaustion', params: const {'rate': 1000001}),
        'rate',
      );
      _expectInvalid(
        _config('tcp_exhaustion', params: const {'rate': 'abc'}),
        'rate',
      );
    });

    test('count acepta 1 y 1_000_000', () {
      final low = _argv(_config('tcp_exhaustion', params: const {'count': 1}));
      expect(low.sublist(6, 8), ['-c', '1']);

      final high = _argv(
        _config('tcp_exhaustion', params: const {'count': 1000000}),
      );
      expect(high.sublist(6, 8), ['-c', '1000000']);
    });

    test('count fuera de rango o no parseable falla', () {
      _expectInvalid(
        _config('tcp_exhaustion', params: const {'count': 0}),
        'count',
      );
      _expectInvalid(
        _config('tcp_exhaustion', params: const {'count': 1000001}),
        'count',
      );
      _expectInvalid(
        _config('tcp_exhaustion', params: const {'count': 'abc'}),
        'count',
      );
    });
  });
}
