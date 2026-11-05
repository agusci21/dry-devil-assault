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
import 'package:dry_devil/integrations/security/token_generator.dart';
import 'package:dry_devil/integrations/storage/hive_nmap_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_settings_store.dart';
import 'package:dry_devil/integrations/tls/tls_certificate_provider.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/services/control_http/control_http_server.dart';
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
import 'package:dry_devil/modules/remote_control/repositories/remote_access/remote_access_repository.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_ui/screens/nmap_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/remote_ui_service.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_registry.dart';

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

  final remoteUi = RemoteUiService(
    registry: UiScreenRegistry.remoteUi(
      nmap: NmapUiScreen(builder: NmapCommandBuilder(), runService: runService),
    ),
  );

  final uiBus = OperationUiBus();
  final server = ControlServer(
    codec: const NdjsonCodec(),
    registry: registry,
    uiBus: uiBus,
    input: StartControlServerInput(port: options.port),
    remoteUi: remoteUi,
  );
  final httpServer = ControlHttpServer(
    codec: const NdjsonCodec(),
    registry: registry,
    uiBus: uiBus,
    tlsProvider: TlsCertificateProvider(processRunner: processRunner),
    remoteUi: remoteUi,
  );

  final started = await server.start();
  if (started is StartControlServerFailed) {
    // El puerto TCP puede estar ocupado por la app del kiosco. La API por
    // WiFi debe arrancar igual: el canal 8765 no es imprescindible para HTTP.
    stderr.writeln(
      'dry_devil_control: no se pudo escuchar en '
      '127.0.0.1:${options.port}: ${started.error.message}; '
      'continúo con la API por WiFi',
    );
  } else {
    final port = started is StartControlServerSuccess
        ? started.port
        : options.port;
    stdout.writeln(
      'dry_devil_control: escuchando en 127.0.0.1:$port '
      '(datos: $dataDir)',
    );
  }

  final remoteRuntime = RemoteAccessRuntime(
    remoteAccess: RemoteAccessService(
      repository: RemoteAccessRepository(store: const HiveSettingsStore()),
      tokenGenerator: const TokenGenerator(),
    ),
    server: httpServer,
    tokenGenerator: const TokenGenerator(),
    // The daemon owns the HTTP listener here; it must bind it directly.
    daemon: null,
  );
  final remoteRead = await remoteRuntime.status(const RemoteApiStatusInput());
  switch (remoteRead) {
    case RemoteApiStatusSuccess(:final status):
      if (status.config.enabled) {
        final applied = await remoteRuntime.apply(
          ApplyRemoteAccessInput(status.config),
        );
        if (applied case RemoteApiStatusFailed(:final error)) {
          stderr.writeln(
            'dry_devil_control: no se pudo arrancar la API por WiFi: '
            '${error.message}',
          );
        }
      }
    case RemoteApiStatusFailed(:final error):
      stderr.writeln(
        'dry_devil_control: no se pudo leer la configuración de la API por '
        'WiFi: ${error.message}',
      );
  }

  var closing = false;
  Future<void> shutdown() async {
    if (closing) return;
    closing = true;
    await server.stop();
    await httpServer.stop();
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
