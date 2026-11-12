import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/hcx_output/directory_hcx_capture_files.dart';

void main() {
  test(
    'prepare writes pcapng into the persistent captures directory',
    () async {
      final base = await Directory.systemTemp.createTemp('dir_hcx_files_');
      addTearDown(() => base.delete(recursive: true));
      final files = DirectoryHcxCaptureFiles(
        rootPath: '${base.path}/handshakes',
      );

      final paths = await files.prepare('id_prueba');

      final relativePath = paths.pcapngPath.substring(base.path.length);
      expect(relativePath, startsWith('/handshakes/captures/'));
      expect(relativePath, isNot(contains('/handshakes/tmp/')));
      expect(paths.pcapngPath, endsWith('id_prueba.pcapng'));
      expect(
        await Directory('${base.path}/handshakes/captures').exists(),
        isTrue,
      );
    },
  );
}
