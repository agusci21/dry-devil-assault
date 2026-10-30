import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/hashcat/hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/hashcat_resources.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_resources.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

void main() {
  test('uses the default bundle and files when none are injected', () {
    expect(HashcatResources(), isA<IHashcatResources>());
  });

  group('syncRules', () {
    test('writes the assets and skips unchanged files', () async {
      final base = await Directory.systemTemp.createTemp('hashcat_rules_');
      addTearDown(() => base.delete(recursive: true));
      final files = HashcatFiles(directoryResolver: () async => base);
      final bundle = _TestAssetBundle({
        'assets/hashcat/rules/dd_basic.rule': ':\n',
        'assets/hashcat/rules/dd_leet.rule': 'c\nso0\n',
      });
      final resources = HashcatResources(bundle: bundle, files: files);

      final paths = await resources.syncRules([
        'dd_basic.rule',
        'dd_leet.rule',
      ]);

      final root = await files.resourcesRoot();
      expect(paths, [
        '${root.path}/rules/dd_basic.rule',
        '${root.path}/rules/dd_leet.rule',
      ]);
      expect(await File(paths.first).readAsString(), ':\n');
      expect(await File(paths.last).readAsString(), 'c\nso0\n');

      await File(paths.first).setLastModified(DateTime(2000));
      final again = await resources.syncRules(['dd_basic.rule']);
      expect(again, [paths.first]);
      expect((await File(paths.first).stat()).modified.year, 2000);

      bundle.assets['assets/hashcat/rules/dd_basic.rule'] = 'u\n';
      await resources.syncRules(['dd_basic.rule']);
      expect(await File(paths.first).readAsString(), 'u\n');
    });

    test(
      'sanitizes the target file name and returns nothing for no rules',
      () async {
        final base = await Directory.systemTemp.createTemp('hashcat_rules_');
        addTearDown(() => base.delete(recursive: true));
        final files = HashcatFiles(directoryResolver: () async => base);
        final bundle = _TestAssetBundle({
          'assets/hashcat/rules/odd name.rule': 'x',
        });
        final resources = HashcatResources(bundle: bundle, files: files);

        expect(await resources.syncRules(const []), isEmpty);

        final paths = await resources.syncRules(['odd name.rule']);
        expect(paths.single, endsWith('/rules/odd_name.rule'));
        expect(await File(paths.single).readAsString(), 'x');
      },
    );

    test('throws a FlutterError when the asset is missing', () async {
      final base = await Directory.systemTemp.createTemp('hashcat_rules_');
      addTearDown(() => base.delete(recursive: true));
      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {}),
        files: files,
      );

      await expectLater(
        resources.syncRules(['missing.rule']),
        throwsA(isA<FlutterError>()),
      );
    });
  });

  group('listWordlists', () {
    late Directory base;
    late Directory system;
    late Directory custom;

    setUp(() async {
      base = await Directory.systemTemp.createTemp('hashcat_wordlists_');
      system = Directory('${base.path}/system');
      custom = Directory('${base.path}/custom');
      await system.create(recursive: true);
      await custom.create(recursive: true);

      await File('${system.path}/b.txt').writeAsString('bb');
      await File('${system.path}/a.txt').writeAsString('a');
      await File('${system.path}/notes.md').writeAsString('ignored');
      await File('${system.path}/.hidden.txt').writeAsString('ignored');
      await Directory('${system.path}/.hidden_dir').create();
      await File('${system.path}/.hidden_dir/f.txt').writeAsString('ignored');

      final sub = Directory('${system.path}/sub');
      await sub.create();
      await File('${sub.path}/c.txt').writeAsString('ccc');

      final deep = Directory('${sub.path}/deep');
      await deep.create();
      await File('${deep.path}/d.txt').writeAsString('dddd');

      final deeper = Directory('${deep.path}/deeper');
      await deeper.create();
      await File('${deeper.path}/e.txt').writeAsString('too deep');

      await File('${custom.path}/custom2.txt').writeAsString('custom');
      await File('${custom.path}/custom.txt').writeAsString('custom');
    });

    tearDown(() => base.delete(recursive: true));

    test(
      'scans system and custom directories with depth and filters',
      () async {
        final files = HashcatFiles(directoryResolver: () async => base);
        final resources = HashcatResources(
          bundle: _TestAssetBundle(const {}),
          files: files,
          searchDirectories: ['${system.path}/', system.path],
        );

        final wordlists = await resources.listWordlists(
          customDirectory: custom.path,
        );

        expect(wordlists.map((wordlist) => wordlist.name), [
          'a.txt',
          'b.txt',
          'c.txt',
          'custom.txt',
          'custom2.txt',
          'd.txt',
        ]);
        expect(wordlists.map((wordlist) => wordlist.path), [
          '${system.path}/a.txt',
          '${system.path}/b.txt',
          '${system.path}/sub/c.txt',
          '${custom.path}/custom.txt',
          '${custom.path}/custom2.txt',
          '${system.path}/sub/deep/d.txt',
        ]);
        expect(wordlists.map((wordlist) => wordlist.source), [
          HashcatWordlistSource.system,
          HashcatWordlistSource.system,
          HashcatWordlistSource.system,
          HashcatWordlistSource.custom,
          HashcatWordlistSource.custom,
          HashcatWordlistSource.system,
        ]);
        expect(wordlists.first.sizeBytes, 1);
        expect(wordlists[1].sizeBytes, 2);
        expect(
          wordlists.where((wordlist) => wordlist.name == 'e.txt'),
          isEmpty,
        );
      },
    );

    test('ignores empty custom directories and missing roots', () async {
      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {}),
        files: files,
        searchDirectories: const [],
      );

      expect(await resources.listWordlists(), isEmpty);
      expect(await resources.listWordlists(customDirectory: '   '), isEmpty);
      expect(
        await resources.listWordlists(
          customDirectory: '${base.path}/does-not-exist',
        ),
        isEmpty,
      );
    });

    test('filters files above the size limit', () async {
      final sizes = Directory('${base.path}/sizes');
      await sizes.create();
      await File('${sizes.path}/small.txt').writeAsString('ab');
      await File('${sizes.path}/large.txt').writeAsString('abcdef');

      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {}),
        files: files,
        searchDirectories: [sizes.path],
        maxWordlistBytes: 2,
      );

      final wordlists = await resources.listWordlists();

      expect(wordlists.map((wordlist) => wordlist.name), ['small.txt']);
      expect(wordlists.single.sizeBytes, 2);
    });

    test('deduplicates repeated roots and sorts same names by path', () async {
      final first = Directory('${base.path}/first');
      final second = Directory('${base.path}/second');
      await first.create();
      await second.create();
      await File('${first.path}/same.txt').writeAsString('one');
      await File('${second.path}/same.txt').writeAsString('two');

      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {}),
        files: files,
        searchDirectories: [first.path, second.path, first.path],
      );

      final wordlists = await resources.listWordlists();

      expect(wordlists.map((wordlist) => wordlist.path), [
        '${first.path}/same.txt',
        '${second.path}/same.txt',
      ]);
    });

    test('caps the result at 200 wordlists', () async {
      final many = Directory('${base.path}/many');
      await many.create();
      for (var index = 0; index < 205; index++) {
        final name = 'w${index.toString().padLeft(3, '0')}.txt';
        await File('${many.path}/$name').writeAsString('x');
      }

      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {}),
        files: files,
        searchDirectories: [many.path],
      );

      final wordlists = await resources.listWordlists();

      expect(wordlists, hasLength(200));
      expect(wordlists.first.name, 'w000.txt');
      expect(wordlists.last.name, 'w199.txt');
    });

    test('copies the bundled wordlist on the first call', () async {
      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {
          'assets/hashcat/wordlists/dd_common.txt': 'wifi\ncasa\n',
        }),
        files: files,
        searchDirectories: const [],
      );

      final wordlists = await resources.listWordlists();

      final bundled = wordlists.single;
      expect(bundled.name, 'dd_common.txt');
      expect(bundled.source, HashcatWordlistSource.bundled);
      expect(bundled.sizeBytes, 10);
      expect(
        bundled.path,
        '${base.path}/dry_devil/hashcat/resources/wordlists/dd_common.txt',
      );
      expect(await File(bundled.path).readAsString(), 'wifi\ncasa\n');
    });

    test('does not rewrite an up-to-date bundled wordlist', () async {
      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {
          'assets/hashcat/wordlists/dd_common.txt': 'wifi\ncasa\n',
        }),
        files: files,
        searchDirectories: const [],
      );

      final first = await resources.listWordlists();
      final target = File(first.single.path);
      await target.setLastModified(DateTime(2000));

      final second = await resources.listWordlists();

      expect(second.map((wordlist) => wordlist.name), ['dd_common.txt']);
      expect(second.single.source, HashcatWordlistSource.bundled);
      expect((await target.stat()).modified.year, 2000);
    });

    test('replaces a corrupted bundled copy', () async {
      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {
          'assets/hashcat/wordlists/dd_common.txt': 'wifi\ncasa\n',
        }),
        files: files,
        searchDirectories: const [],
      );

      final first = await resources.listWordlists();
      final target = File(first.single.path);
      await target.writeAsBytes([0xFF, 0xFE]);

      final second = await resources.listWordlists();

      expect(second.single.name, 'dd_common.txt');
      expect(await target.readAsString(), 'wifi\ncasa\n');
    });

    test('tolerates a missing bundled asset', () async {
      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {}),
        files: files,
        searchDirectories: [system.path],
      );

      final wordlists = await resources.listWordlists();

      expect(wordlists.map((wordlist) => wordlist.name), [
        'a.txt',
        'b.txt',
        'c.txt',
        'd.txt',
      ]);
      expect(
        wordlists.map((wordlist) => wordlist.source),
        everyElement(HashcatWordlistSource.system),
      );
    });

    test('lists the bundled wordlist alongside system roots', () async {
      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {
          'assets/hashcat/wordlists/dd_common.txt': 'wifi\n',
        }),
        files: files,
        searchDirectories: [system.path],
      );

      final wordlists = await resources.listWordlists();

      expect(wordlists.map((wordlist) => wordlist.name), [
        'a.txt',
        'b.txt',
        'c.txt',
        'd.txt',
        'dd_common.txt',
      ]);
      expect(wordlists.last.source, HashcatWordlistSource.bundled);
      expect(
        wordlists.take(4).map((wordlist) => wordlist.source),
        everyElement(HashcatWordlistSource.system),
      );
    });
  });

  group('writeSsidWordlist', () {
    test('writes one line per non-blank candidate', () async {
      final base = await Directory.systemTemp.createTemp('hashcat_ssid_');
      addTearDown(() => base.delete(recursive: true));
      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {}),
        files: files,
      );

      final path = await resources.writeSsidWordlist('job/1', [
        'alpha',
        '',
        '   ',
        'alpha',
        'beta',
      ]);

      expect(
        path,
        '${base.path}/dry_devil/hashcat/jobs/job_1/'
        'ssid_candidates.txt',
      );
      expect(await File(path).readAsString(), 'alpha\nbeta\n');
    });

    test('writes an empty file for no candidates', () async {
      final base = await Directory.systemTemp.createTemp('hashcat_ssid_');
      addTearDown(() => base.delete(recursive: true));
      final files = HashcatFiles(directoryResolver: () async => base);
      final resources = HashcatResources(
        bundle: _TestAssetBundle(const {}),
        files: files,
      );

      final path = await resources.writeSsidWordlist('empty', const []);

      expect(await File(path).readAsString(), isEmpty);
    });
  });
}

/// Bundle mínimo que sirve cadenas desde un mapa en memoria.
final class _TestAssetBundle extends AssetBundle {
  _TestAssetBundle(this.assets);

  final Map<String, String> assets;

  @override
  Future<ByteData> load(String key) async {
    throw UnimplementedError('load() no se usa en estos tests');
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final value = assets[key];
    if (value == null) throw FlutterError('asset missing: $key');
    return value;
  }
}
