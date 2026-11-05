import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/provision/provision_arguments.dart';

ProvisionArguments _parse(List<String> args) {
  return ProvisionArguments.parse(args, defaultDataDir: '/default/data');
}

void main() {
  group('ProvisionArguments.parse', () {
    test('uses the defaults when no flag is given', () {
      final options = _parse(const []);

      expect(options.dataDir, '/default/data');
      expect(options.enableRemote, isFalse);
      expect(options.disableRemote, isFalse);
      expect(options.printToken, isFalse);
      expect(options.help, isFalse);
      expect(options.error, isNull);
    });

    test('parses --data-dir', () {
      final options = _parse(const ['--data-dir', '/tmp/dry-devil']);

      expect(options.dataDir, '/tmp/dry-devil');
      expect(options.error, isNull);
    });

    test('parses --enable-remote', () {
      final options = _parse(const ['--enable-remote']);

      expect(options.enableRemote, isTrue);
      expect(options.disableRemote, isFalse);
      expect(options.error, isNull);
    });

    test('parses --disable-remote', () {
      final options = _parse(const ['--disable-remote']);

      expect(options.enableRemote, isFalse);
      expect(options.disableRemote, isTrue);
      expect(options.error, isNull);
    });

    test('parses --print-token', () {
      final options = _parse(const ['--print-token']);

      expect(options.printToken, isTrue);
      expect(options.error, isNull);
    });

    test('parses help in both spellings', () {
      expect(_parse(const ['-h']).help, isTrue);
      expect(_parse(const ['--help']).help, isTrue);
      expect(_parse(const ['--help']).error, isNull);
    });

    test('parses several flags together', () {
      final options = _parse(const [
        '--enable-remote',
        '--print-token',
        '--data-dir',
        '/srv/data',
      ]);

      expect(options.enableRemote, isTrue);
      expect(options.printToken, isTrue);
      expect(options.dataDir, '/srv/data');
      expect(options.error, isNull);
    });

    test('reports an empty --data-dir value', () {
      for (final args in const [
        ['--data-dir'],
        ['--data-dir', ''],
        ['--data-dir', '   '],
      ]) {
        final options = _parse(args);

        expect(options.error, isNotNull);
        expect(options.dataDir, '/default/data');
      }
    });

    test('reports --data-dir followed by another flag', () {
      final options = _parse(const ['--data-dir', '--enable-remote']);

      expect(options.error, isNotNull);
      expect(options.dataDir, '/default/data');
      expect(options.enableRemote, isTrue);
    });

    test('reports unknown flags', () {
      for (final flag in const ['--nope', '-x', 'positional']) {
        final options = _parse([flag]);

        expect(options.error, contains(flag));
        expect(options.dataDir, '/default/data');
      }
    });

    test('rejects --enable-remote together with --disable-remote', () {
      final options = _parse(const ['--enable-remote', '--disable-remote']);

      expect(options.enableRemote, isTrue);
      expect(options.disableRemote, isTrue);
      expect(options.error, isNotNull);
    });
  });
}
