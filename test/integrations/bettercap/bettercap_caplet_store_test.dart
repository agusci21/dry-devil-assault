import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/bettercap/bettercap_caplet_store.dart';

const int _permissionMask = 0x1FF;

void main() {
  group('BettercapCapletStore', () {
    test(
      'crea directorio 0700 y caplet 0600 con el contenido exacto',
      () async {
        final base = await Directory.systemTemp.createTemp('dd_caplet_base');
        addTearDown(() async {
          if (await base.exists()) await base.delete(recursive: true);
        });
        final store = BettercapCapletStore(
          baseDirectory: base,
          random: Random(7),
        );
        const content =
            'set api.rest.address 127.0.0.1\n'
            'set api.rest.username dd_deadbeef\n'
            'set api.rest.password s3cr3t\n'
            'api.rest on\n';

        final caplet = await store.write(content);

        expect(caplet.path, startsWith('${base.path}/dd_bettercap_'));
        expect(caplet.path, endsWith('/engine.cap'));
        expect(await File(caplet.path).readAsString(), content);

        final directory = Directory(File(caplet.path).parent.path);
        expect(
          (await directory.stat()).mode & _permissionMask,
          0x1C0,
          reason: 'directorio 0700',
        );
        expect(
          (await File(caplet.path).stat()).mode & _permissionMask,
          0x180,
          reason: 'caplet 0600',
        );

        await caplet.delete();
      },
    );

    test('usa el directorio temporal del sistema por defecto', () async {
      final store = BettercapCapletStore();

      final caplet = await store.write('api.rest on\n');

      expect(caplet.path, startsWith(Directory.systemTemp.path));
      await caplet.delete();
      expect(await File(caplet.path).exists(), isFalse);
    });

    test('aplica los modos mediante el setter inyectable', () async {
      final base = await Directory.systemTemp.createTemp('dd_caplet_modes');
      addTearDown(() async {
        if (await base.exists()) await base.delete(recursive: true);
      });
      final applied = <String>[];
      final store = BettercapCapletStore(
        baseDirectory: base,
        random: Random(3),
        setMode: (path, mode) async => applied.add('$path:$mode'),
      );

      final caplet = await store.write('api.rest on\n');

      expect(applied, hasLength(2));
      expect(applied.first, endsWith(':700'));
      expect(applied.last, endsWith('engine.cap:600'));

      await caplet.delete();
    });

    test('delete es idempotente y tolera un borrado previo', () async {
      final base = await Directory.systemTemp.createTemp('dd_caplet_delete');
      addTearDown(() async {
        if (await base.exists()) await base.delete(recursive: true);
      });
      final store = BettercapCapletStore(
        baseDirectory: base,
        random: Random(9),
      );
      final caplet = await store.write('api.rest on\n');
      final directory = Directory(File(caplet.path).parent.path);

      await caplet.delete();
      expect(await directory.exists(), isFalse);

      // Segunda llamada: no-op.
      await caplet.delete();
    });

    test('delete tolera que el directorio ya no exista', () async {
      final base = await Directory.systemTemp.createTemp('dd_caplet_gone');
      addTearDown(() async {
        if (await base.exists()) await base.delete(recursive: true);
      });
      final store = BettercapCapletStore(
        baseDirectory: base,
        random: Random(13),
      );
      final caplet = await store.write('api.rest on\n');
      final directory = Directory(File(caplet.path).parent.path);
      await directory.delete(recursive: true);

      await expectLater(caplet.delete(), completes);
    });

    test('toString solo muestra la ruta, nunca el contenido', () async {
      final base = await Directory.systemTemp.createTemp('dd_caplet_tostring');
      addTearDown(() async {
        if (await base.exists()) await base.delete(recursive: true);
      });
      final store = BettercapCapletStore(
        baseDirectory: base,
        random: Random(11),
      );
      const secret = 'set api.rest.password super-secret-value';

      final caplet = await store.write(secret);

      expect(caplet.toString(), contains(caplet.path));
      expect(caplet.toString(), isNot(contains('super-secret-value')));
      expect(caplet.toString(), isNot(contains('password')));

      await caplet.delete();
    });
  });
}
