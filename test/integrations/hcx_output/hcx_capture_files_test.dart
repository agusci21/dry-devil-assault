import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/hcx_output/hcx_capture_files.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';

void main() {
  test('capture paths compare by value', () {
    expect(
      const HcxCaptureFilesPaths(pcapngPath: 'a', hashPath: 'b'),
      const HcxCaptureFilesPaths(pcapngPath: 'a', hashPath: 'b'),
    );
    expect(
      const HcxCaptureFilesPaths(pcapngPath: 'a', hashPath: 'b'),
      isNot(const HcxCaptureFilesPaths(pcapngPath: 'a', hashPath: 'c')),
    );
  });

  test('prepares, reads and deletes capture files', () async {
    final base = await Directory.systemTemp.createTemp('hcx_files_');
    addTearDown(() => base.delete(recursive: true));
    final files = HcxCaptureFiles(directoryResolver: () async => base);
    final paths = await files.prepare('capture/1');
    expect(paths.pcapngPath, endsWith('/captures/capture_1.pcapng'));
    expect(paths.hashPath, endsWith('/capture_1.hc22000'));
    expect(await files.exists(paths.hashPath), isFalse);
    expect(await files.readLines(paths.hashPath), isEmpty);

    await File(paths.hashPath).writeAsString('WPA*01*x\nWPA*02*y\n');
    await File(paths.pcapngPath).writeAsString('dump');
    expect(await files.exists(paths.hashPath), isTrue);
    expect(await files.readLines(paths.hashPath), hasLength(2));

    await files.writeLines(paths.hashPath, ['WPA*01*x']);
    expect(await files.readLines(paths.hashPath), ['WPA*01*x']);
    await files.writeLines(paths.hashPath, const []);
    expect(await files.readLines(paths.hashPath), isEmpty);

    await files.deleteFile(paths.hashPath);
    await files.deleteFile(paths.pcapngPath);
    expect(await files.exists(paths.hashPath), isFalse);
    expect(await files.exists(paths.pcapngPath), isFalse);
    await files.deleteFile(paths.pcapngPath);
  });

  test(
    'falls back to the system temp directory without path_provider',
    () async {
      final files = HcxCaptureFiles();
      final paths = await files.prepare('fallback');
      addTearDown(() async {
        final root = Directory(paths.hashPath).parent;
        if (await root.exists()) await root.delete(recursive: true);
      });
      expect(paths.pcapngPath, contains('dry_devil/handshakes'));
      await File(paths.hashPath).writeAsString('x');
      expect(await files.readLines(paths.hashPath), ['x']);
    },
  );
}
