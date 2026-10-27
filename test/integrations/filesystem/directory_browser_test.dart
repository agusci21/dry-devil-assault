import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/filesystem/directory_browser.dart';
import 'package:dry_devil/integrations/filesystem/i_directory_browser.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';

void main() {
  group('DirectoryEntry', () {
    test('compares by value', () {
      const entry = DirectoryEntry(name: 'logs', path: '/var/logs');
      expect(entry, const DirectoryEntry(name: 'logs', path: '/var/logs'));
      expect(
        entry,
        isNot(const DirectoryEntry(name: 'logs', path: '/tmp/logs')),
      );
      expect(
        entry.hashCode,
        const DirectoryEntry(name: 'logs', path: '/var/logs').hashCode,
      );
    });
  });

  group('DirectoryBrowser', () {
    late Directory root;
    const IDirectoryBrowser browser = DirectoryBrowser();

    setUp(() async {
      root = await Directory.systemTemp.createTemp('dry_devil_browser_');
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    group('list', () {
      test('lists only subdirectories, sorted case-insensitively', () async {
        await Directory('${root.path}/beta').create();
        await Directory('${root.path}/Alpha').create();
        await Directory('${root.path}/alpha').create();
        await Directory('${root.path}/Zeta').create();
        await File('${root.path}/file.txt').writeAsString('x');
        await Link('${root.path}/linked').create('${root.path}/beta');

        final result = await browser.list(root.path);

        expect(result.isSuccess, isTrue);
        final entries = result.valueOrNull!;
        expect(entries.map((entry) => entry.name), [
          'Alpha',
          'alpha',
          'beta',
          'Zeta',
        ]);
        expect(entries.map((entry) => entry.path), [
          '${root.path}/Alpha',
          '${root.path}/alpha',
          '${root.path}/beta',
          '${root.path}/Zeta',
        ]);
        expect(
          () => entries.add(const DirectoryEntry(name: 'x', path: '/x')),
          throwsUnsupportedError,
        );
      });

      test('accepts a trailing separator', () async {
        await Directory('${root.path}/child').create();

        final result = await browser.list('${root.path}/');

        expect(result.valueOrNull!.map((entry) => entry.name), ['child']);
      });

      test('returns an empty list for an empty directory', () async {
        final result = await browser.list(root.path);

        expect(result.valueOrNull, isEmpty);
      });

      test('fails with NotFound for a missing path', () async {
        final result = await browser.list('${root.path}/missing');

        expect(result.isFailure, isTrue);
        expect(result.errorOrNull, isA<NotFound>());
        expect(result.errorOrNull!.code, 'directory_not_found');
      });

      test('fails with InvalidOperation when the path is a file', () async {
        final file = File('${root.path}/file.txt');
        await file.writeAsString('x');

        final result = await browser.list(file.path);

        expect(result.isFailure, isTrue);
        expect(result.errorOrNull, isA<InvalidOperation>());
        expect(result.errorOrNull!.code, 'not_a_directory');
      });
    });

    group('isWritable', () {
      test('reports an existing temporary directory as writable', () async {
        final result = await browser.isWritable(root.path);

        expect(result.valueOrNull, isTrue);
        final leftovers = await root
            .list()
            .where((entry) => entry.path.contains('.dry_devil_write_probe_'))
            .toList();
        expect(leftovers, isEmpty);
      });

      test('reports a missing path as not writable', () async {
        final result = await browser.isWritable('${root.path}/missing');

        expect(result, isA<Success<bool>>());
        expect(result.valueOrNull, isFalse);
      });

      test('reports a file as not writable', () async {
        final file = File('${root.path}/file.txt');
        await file.writeAsString('x');

        final result = await browser.isWritable(file.path);

        expect(result.valueOrNull, isFalse);
      });

      test('reports a directory that rejects writes as not writable', () async {
        // procfs directories accept no new files, even for root.
        final result = await browser.isWritable('/proc/self');

        expect(result.valueOrNull, isFalse);
      });
    });

    test('maps a listing error to CouldNotExecute', () async {
      final failing = DirectoryBrowser(
        lister: (_) =>
            Stream<FileSystemEntity>.error(const FileSystemException('denied')),
      );

      final result = await failing.list(root.path);

      expect(result, isA<Failure<List<DirectoryEntry>>>());
      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull?.code, 'directory_list_failed');
    });

    test('ignores a cleanup failure after a successful probe', () async {
      final writable = DirectoryBrowser(
        deleter: (_) async => throw const FileSystemException('busy'),
      );

      final result = await writable.isWritable(root.path);

      expect(result.valueOrNull, isTrue);
      final leftovers = await root
          .list()
          .where((entry) => entry.path.contains('.dry_devil_write_probe_'))
          .toList();
      expect(leftovers, hasLength(1));
      for (final leftover in leftovers) {
        await leftover.delete();
      }
    });

    group('parentOf', () {
      test('returns the normalized parent or root', () {
        expect(browser.parentOf('/a/b'), '/a');
        expect(browser.parentOf('/a'), '/');
        expect(browser.parentOf('/'), '/');
        expect(browser.parentOf('/a/b/'), '/a');
      });
    });
  });
}
