// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Servicio de control headless de Dry Devil.
//
// Expone el mismo protocolo NDJSON que la app en 127.0.0.1:8765, sin depender
// de Flutter ni de un display. El daemon Bluetooth (scripts/bt/btshell.py)
// puentea el canal SPP a este puerto.
//
// Uso:
//   dry_devil_control [--port 8765] [--data-dir /ruta]
//
// Variables:
//   DRY_DEVIL_DATA_DIR  directorio de Hive (por defecto el mismo de la app)
import 'dart:async';
import 'dart:io';

import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/process/process_runner.dart';
import 'package:dry_devil/integrations/storage/hive_nmap_history_store.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/services/control_server/control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_input.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_output.dart';
import 'package:dry_devil/modules/control_api/services/operations/nmap_scan_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_ui_bus.dart';
import 'package:dry_devil/modules/control_api/services/operations/system_ping_operation.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/nmap/nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';

Future<void> main(List<String> arguments) async {
  final options = _Options.parse(arguments);

  final dataDir = options.dataDir;
  Directory(dataDir).createSync(recursive: true);
  Hive.init(dataDir);

  final processRunner = ProcessRunner();
  final nmapRepository = NmapRepository(processRunner: processRunner);
  final runService = NmapRunService(
    service: NmapService(repository: nmapRepository),
    reportParser: NmapReportParser(),
    historyService: NmapHistoryService(
      repository: NmapHistoryRepository(store: const HiveNmapHistoryStore()),
    ),
  );

  final registry = OperationRegistry([
    NmapScanOperation(
      runService: runService,
      commandBuilder: NmapCommandBuilder(),
    ),
    SystemPingOperation(processRunner),
  ]);

  final server = ControlServer(
    codec: const NdjsonCodec(),
    registry: registry,
    uiBus: OperationUiBus(),
    input: StartControlServerInput(port: options.port),
  );

  final started = await server.start();
  if (started is StartControlServerFailed) {
    stderr.writeln(
      'dry_devil_control: no se pudo escuchar en '
      '127.0.0.1:${options.port}: ${started.error.message}',
    );
    exit(1);
  }

  final port = started is StartControlServerSuccess
      ? started.port
      : options.port;
  stdout.writeln(
    'dry_devil_control: escuchando en 127.0.0.1:$port '
    '(datos: $dataDir)',
  );

  var closing = false;
  Future<void> shutdown() async {
    if (closing) return;
    closing = true;
    await server.stop();
    await Hive.close();
    exit(0);
  }

  ProcessSignal.sigterm.watch().listen((_) => shutdown());
  ProcessSignal.sigint.watch().listen((_) => shutdown());

  await Completer<void>().future;
}

final class _Options {
  const _Options({required this.port, required this.dataDir});

  final int port;
  final String dataDir;

  factory _Options.parse(List<String> arguments) {
    var port = 8765;
    var dataDir =
        Platform.environment['DRY_DEVIL_DATA_DIR'] ??
        '${Platform.environment['HOME'] ?? '/root'}'
            '/.local/share/com.example.dry_devil';

    for (var index = 0; index < arguments.length; index++) {
      switch (arguments[index]) {
        case '--port':
          if (index + 1 < arguments.length) {
            port = int.tryParse(arguments[++index]) ?? port;
          }
        case '--data-dir':
          if (index + 1 < arguments.length) {
            dataDir = arguments[++index];
          }
        case '--help' || '-h':
          stdout.writeln(
            'uso: dry_devil_control [--port 8765] [--data-dir /ruta]',
          );
          exit(0);
      }
    }

    return _Options(port: port, dataDir: dataDir);
  }
}
