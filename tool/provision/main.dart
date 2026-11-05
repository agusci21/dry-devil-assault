// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Aprovisionamiento headless de la API de control remoto por WiFi.
//
// Activa o desactiva la API y garantiza un token válido en la misma caja Hive
// que usa el kiosco, sin abrir la UI. Pensado para firstboot y scripts de campo.
//
// Uso:
//   dry_devil_provision [--enable-remote|--disable-remote] [--print-token]
//                       [--data-dir /ruta]
//
// Variables:
//   DRY_DEVIL_DATA_DIR  directorio de Hive (por defecto el mismo de la app)
import 'dart:io';

import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/provision/provision_arguments.dart';
import 'package:dry_devil/integrations/security/token_generator.dart';
import 'package:dry_devil/integrations/storage/hive_settings_store.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/input_output/provision_remote/provision_remote_input.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/input_output/provision_remote/provision_remote_output.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/remote_provisioning_service.dart';

const String _usage =
    'uso: dry_devil_provision [--enable-remote|--disable-remote] '
    '[--print-token] [--data-dir /ruta]';

Future<void> main(List<String> arguments) async {
  final defaultDataDir =
      Platform.environment['DRY_DEVIL_DATA_DIR'] ??
      '${Platform.environment['HOME'] ?? '/root'}'
          '/.local/share/com.example.dry_devil';
  final options = ProvisionArguments.parse(
    arguments,
    defaultDataDir: defaultDataDir,
  );

  if (options.help) {
    stdout.writeln(_usage);
    exit(0);
  }

  if (options.error != null) {
    stderr.writeln('dry_devil_provision: ${options.error}');
    stderr.writeln(_usage);
    exit(2);
  }

  Directory(options.dataDir).createSync(recursive: true);
  Hive.init(options.dataDir);

  final service = RemoteProvisioningService(
    store: const HiveSettingsStore(),
    tokenGenerator: const TokenGenerator(),
  );
  final output = await service.provision(
    ProvisionRemoteInput(
      enabled: options.enableRemote
          ? true
          : options.disableRemote
          ? false
          : null,
    ),
  );

  await Hive.close();

  switch (output) {
    case ProvisionRemoteSuccess(:final config, :final tokenGenerated):
      stderr.writeln(
        'dry_devil_provision: API por WiFi '
        '${config.enabled ? 'activada' : 'desactivada'} '
        '(http ${config.httpPort}, https ${config.httpsPort}, '
        'auth ${config.authEnabled ? 'on' : 'off'}, '
        'token ${config.hasToken ? 'presente' : 'ausente'}'
        '${tokenGenerated ? ', generado' : ''})',
      );
      if (options.printToken) {
        stdout.writeln(config.token);
      }
      exit(0);
    case ProvisionRemoteFailed(:final error):
      stderr.writeln(
        'dry_devil_provision: no se pudo aprovisionar la API por WiFi: '
        '${error.message}',
      );
      exit(1);
  }
}
