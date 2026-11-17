import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/services/command_builder/wireless_argv_builder.dart';

const WirelessArgvBuilder _builder = WirelessArgvBuilder();
const String _interface = 'wlan0mon';
const String _bssid = 'AA:BB:CC:DD:EE:FF';
const String _client = '11:22:33:44:55:66';

DosRunConfig _config(String techniqueId, Map<String, Object?> params) {
  return DosRunConfig(
    techniqueId: techniqueId,
    target: '',
    params: {'interface': _interface, ...params},
  );
}

List<String> _argv(String techniqueId, Map<String, Object?> params) {
  final result = _builder.build(_config(techniqueId, params));
  expect(result.isSuccess, isTrue, reason: '$techniqueId: $result');
  return result.valueOrNull!;
}

void main() {
  group('WirelessArgvBuilder deauth', () {
    test('usa aireplay-ng y el BSSID antes de la interfaz', () {
      final argv = _argv('deauth_flood', {'bssid': _bssid});

      expect(argv, ['aireplay-ng', '--deauth', '0', '-a', _bssid, _interface]);
      expect(argv.first, 'aireplay-ng');
      expect(argv.contains('--deauth'), isTrue);
      expect(argv.contains('-c'), isFalse);
    });

    test('añade el cliente solo cuando se configura', () {
      final argv = _argv('deauth_flood', {'bssid': _bssid, 'client': _client});

      expect(argv, [
        'aireplay-ng',
        '--deauth',
        '0',
        '-a',
        _bssid,
        '-c',
        _client,
        _interface,
      ]);
    });

    test('rechaza BSSID y cliente inválidos con error tipado', () {
      for (final params in [
        <String, Object?>{},
        {'bssid': 'no-es-mac'},
        {'bssid': '00:00:00:00:00:00'},
        {'bssid': _bssid, 'client': 'zz:zz'},
        {'bssid': _bssid, 'client': '00:00:00:00:00:00'},
      ]) {
        final result = _builder.build(_config('deauth_flood', params));
        expect(result, isA<Failure<List<String>>>());
        final field = params.containsKey('client') ? 'client' : 'bssid';
        expect(result.errorOrNull?.code, 'dos_invalid_$field');
      }
    });
  });

  group('WirelessArgvBuilder auth', () {
    test('usa mdk4 y el subcomando a después de la interfaz', () {
      final argv = _argv('auth_flood', const {});

      expect(argv, ['mdk4', _interface, 'a']);
      expect(argv.first, 'mdk4');
    });

    test('agrega -a con BSSID opcional', () {
      final argv = _argv('auth_flood', {'bssid': _bssid});

      expect(argv, ['mdk4', _interface, 'a', '-a', _bssid]);
    });

    test('rechaza un BSSID inválido', () {
      for (final bssid in ['no-es-mac', '00:00:00:00:00:00']) {
        final result = _builder.build(_config('auth_flood', {'bssid': bssid}));

        expect(result, isA<Failure<List<String>>>());
        expect(result.errorOrNull?.code, 'dos_invalid_bssid');
      }
    });
  });

  group('WirelessArgvBuilder beacon', () {
    test('usa mdk4 y el subcomando b, sin BSSID', () {
      final argv = _argv('beacon_flood', const {});

      expect(argv, ['mdk4', _interface, 'b']);
      expect(argv.first, 'mdk4');
    });
  });

  group('WirelessArgvBuilder interface', () {
    test('rechaza una interfaz inválida o ausente', () {
      for (final params in [
        <String, Object?>{},
        {'interface': 'interfaz con espacios'},
      ]) {
        final result = _builder.build(
          DosRunConfig(techniqueId: 'beacon_flood', target: '', params: params),
        );
        expect(result, isA<Failure<List<String>>>());
        expect(result.errorOrNull?.code, 'dos_invalid_interface');
      }
    });

    test('nunca devuelve la interfaz como primer token', () {
      for (final id in ['deauth_flood', 'auth_flood', 'beacon_flood']) {
        final argv = _argv(id, {'bssid': _bssid});
        expect(argv.first, isNot(_interface), reason: id);
        expect(const {'aireplay-ng', 'mdk4'}, contains(argv.first), reason: id);
      }
    });
  });
}
