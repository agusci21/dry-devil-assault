import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/storage/hive_bootstrap.dart';

void main() {
  test('init sets the Hive home path without throwing', () {
    final dir = Directory.systemTemp.createTempSync('dry_devil_hive');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    expect(() => HiveBootstrap.init(dir.path), returnsNormally);
  });
}
