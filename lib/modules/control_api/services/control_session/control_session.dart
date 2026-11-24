import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/entities/control_envelope.dart';
import 'package:dry_devil/modules/control_api/services/control_session/i_control_line_channel.dart';
import 'package:dry_devil/modules/control_api/services/control_trust/i_control_trust_gate.dart';
import 'package:dry_devil/modules/control_api/services/control_trust/input_output/control_trust_models.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/services/i_remote_ui_service.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/i_artifact_transfer_service.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/input_output/artifact_models.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Transport-agnostic state machine for the v1 NDJSON control protocol.
///
/// One instance handles one peer: it allows at most one operation in flight
/// and serializes every outgoing line so a live `output` chunk can never
/// interleave with a `result` line. TCP, HTTP and WebSocket adapters only need
/// to feed lines into [handleLine] and provide an [IControlLineChannel].
final class ControlSession {
  ControlSession({
    required NdjsonCodec codec,
    required IOperationRegistry registry,
    required IOperationUiBus uiBus,
    required IControlLineChannel channel,
    this.sessionId = 'local',
    IRemoteUiService? remoteUi,
    IArtifactTransferService? artifacts,
    IControlTrustGate? trustGate,
  }) : _codec = codec,
       _registry = registry,
       _uiBus = uiBus,
       _channel = channel,
       _remoteUi = remoteUi,
       _artifacts = artifacts,
       _trustGate = trustGate,
       _authenticated = trustGate == null {
    final remoteUi = _remoteUi;
    if (remoteUi != null) {
      _remoteUiSubscription = remoteUi.events
          .where((outbound) => outbound.sessionId == sessionId)
          .listen(_handleRemoteUiOutbound);
    }
    if (trustGate != null) {
      // Una conexión que no completa el handshake no puede retener el único
      // slot de control HTTP/WS indefinidamente.
      _authTimer = Timer(const Duration(seconds: _authGraceSeconds), () {
        if (!_authenticated) unawaited(close());
      });
    }
  }

  final NdjsonCodec _codec;
  final IOperationRegistry _registry;
  final IOperationUiBus _uiBus;
  final IControlLineChannel _channel;
  final IRemoteUiService? _remoteUi;
  final IArtifactTransferService? _artifacts;
  final IControlTrustGate? _trustGate;
  final String sessionId;

  static const int _challengeTtlSeconds = 120;
  static const int _authGraceSeconds = 30;
  static const int _maxAuthFailures = 3;
  static const String _untrustedCode = 'control_untrusted';
  static const String _forbiddenCode = 'control_forbidden';
  static const String _trustedDevicesModule = 'trusted_devices';

  StreamSubscription<UiOutbound>? _remoteUiSubscription;
  Timer? _authTimer;
  final Completer<void> _done = Completer<void>();
  Future<void> _writeQueue = Future<void>.value();
  bool _closing = false;
  _ActiveOperation? _active;

  /// `false` cuando hay un gate de confianza y el peer todavía no firmó el
  /// challenge. Sin gate (`null`) la sesión arranca autenticada por legado.
  bool _authenticated;

  String? _challenge;
  DateTime? _challengeAt;
  int _authFailures = 0;
  TrustedDevice? _trustedDevice;
  TrustedDeviceRole _role = TrustedDeviceRole.peer;

  /// Dispositivo de confianza autenticado en esta sesión, si lo hay.
  TrustedDevice? get trustedDevice => _trustedDevice;

  /// Se completa al cerrar la sesión (incluido el timeout de autenticación).
  /// Los adaptadores lo usan para liberar el slot aunque el cuerpo HTTP siga
  /// abierto.
  Future<void> get done => _done.future;

  /// Transferencias de artefactos abiertas por esta sesión. `cancel` solo
  /// aborta los ids que abrió este peer; el resto sigue el flujo de `execute`.
  final Set<String> _artifactTransfers = <String>{};

  /// Processes one raw NDJSON line and writes the corresponding reply.
  Future<void> handleLine(String line) async {
    final decoded = _codec.decodeLine(line);
    if (decoded is Failure<ControlEnvelope>) {
      _sendError(_messageId(line), const InvalidOperation('invalid_message'));
      return;
    }

    final message = (decoded as Success<ControlEnvelope>).value;
    if (!_authenticated) {
      if (message.type == 'hello') {
        final auth = message.payload['auth'];
        if (auth is Map) {
          await _authenticate(message, Map<String, dynamic>.from(auth));
        } else {
          _sendChallenge(message);
        }
        return;
      }
      _sendError(message.id, const InvalidOperation(_untrustedCode));
      return;
    }

    switch (message.type) {
      case 'hello':
        _sendHello(message);
      case 'catalog':
        _sendCatalog(message);
      case 'ping':
        _send(ControlEnvelope(id: message.id, type: 'pong'));
      case 'execute':
        await _handleExecute(message);
      case 'cancel':
        await _handleCancel(message);
      case 'artifact.list':
        await _handleArtifactList(message);
      case 'artifact.get':
        await _handleArtifactGet(message);
      case 'artifact.put.begin':
        await _handleArtifactPutBegin(message);
      case 'artifact.put.chunk':
        await _handleArtifactPutChunk(message);
      case 'artifact.put.end':
        await _handleArtifactPutEnd(message);
      case 'artifact.abort':
        await _handleArtifactAbort(message);
      case 'ui.open':
        await _handleUiOpen(message);
      case 'ui.navigate':
        await _handleUiNavigate(message);
      case 'ui.event':
        await _handleUiEvent(message);
      case 'ui.close':
        _handleUiClose();
      default:
        _sendError(message.id, const InvalidOperation('invalid_message'));
    }
  }

  /// Cancels the active operation, drains pending writes and closes the
  /// transport. Safe to call more than once.
  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    if (!_done.isCompleted) _done.complete();
    _authTimer?.cancel();
    _authTimer = null;
    final active = _active;
    _active = null;
    active?.operation.cancel();

    final artifacts = _artifacts;
    final transfers = _artifactTransfers.toList();
    _artifactTransfers.clear();
    if (artifacts != null) {
      for (final transferId in transfers) {
        await _ignore(artifacts.abort(transferId));
      }
    }

    await _remoteUiSubscription?.cancel();
    _remoteUiSubscription = null;
    _remoteUi?.close(sessionId);

    await _ignore(_writeQueue);
    await _ignore(_channel.close());
  }

  /// Emite el challenge vigente o genera uno nuevo si no hay o ya expiró.
  void _sendChallenge(ControlEnvelope hello) {
    final gate = _trustGate;
    if (gate == null) return;
    final now = DateTime.now();
    final createdAt = _challengeAt;
    if (_challenge == null ||
        createdAt == null ||
        now.difference(createdAt) >
            const Duration(seconds: _challengeTtlSeconds)) {
      _challenge = base64Encode(gate.newChallenge());
      _challengeAt = now;
    }

    _send(
      ControlEnvelope(
        id: hello.id,
        type: 'auth.challenge',
        payload: {'nonce': _challenge, 'expires_in': _challengeTtlSeconds},
      ),
    );
  }

  Future<void> _authenticate(
    ControlEnvelope hello,
    Map<String, dynamic> auth,
  ) async {
    final gate = _trustGate;
    if (gate == null) return;

    final schemaVersion = auth['schema_version'];
    final deviceId = auth['device_id'];
    final client = auth['client'];
    final nonce = auth['nonce'];
    final signatureValue = auth['signature'];
    if (schemaVersion != 1 ||
        deviceId is! String ||
        deviceId.trim().isEmpty ||
        client is! String ||
        client.trim().isEmpty ||
        nonce is! String ||
        nonce.isEmpty ||
        signatureValue is! String ||
        signatureValue.isEmpty) {
      await _failAuth(hello.id, const InvalidOperation(_untrustedCode));
      return;
    }

    final nonceBytes = _decodeBase64(nonce);
    final signature = _decodeBase64(signatureValue);
    if (nonceBytes == null ||
        nonceBytes.length != 32 ||
        signature == null ||
        signature.length != 64) {
      await _failAuth(hello.id, const InvalidOperation(_untrustedCode));
      return;
    }

    final challenge = _challenge;
    final createdAt = _challengeAt;
    if (challenge == null ||
        createdAt == null ||
        DateTime.now().difference(createdAt) >
            const Duration(seconds: _challengeTtlSeconds)) {
      _sendChallenge(hello);
      return;
    }

    final authenticated = await gate.authenticate(
      AuthenticateControlInput(
        challenge: challenge,
        deviceId: deviceId,
        client: client,
        nonce: nonce,
        signature: signature,
      ),
    );
    switch (authenticated) {
      case AuthenticateControlFailed(:final error):
        await _failAuth(hello.id, error);
      case AuthenticateControlSuccess(:final device):
        final signed = await gate.signHello(
          SignControlHelloInput(challenge: challenge, clientNonce: nonce),
        );
        switch (signed) {
          case SignControlHelloFailed(:final error):
            await _failAuth(hello.id, error);
          case SignControlHelloSuccess(
            :final deviceId,
            signature: final helloSignature,
          ):
            _authenticated = true;
            _authTimer?.cancel();
            _authTimer = null;
            _trustedDevice = device;
            _role = device.role;
            _authFailures = 0;
            _sendHello(
              hello,
              ack: {
                'schema_version': 1,
                'device_id': deviceId,
                'challenge': challenge,
                'client_nonce': nonce,
                'signature': base64Encode(helloSignature),
              },
            );
        }
    }
  }

  Future<void> _failAuth(String id, AppError error) async {
    _sendError(id, error);
    _authFailures++;
    if (_authFailures >= _maxAuthFailures) {
      await close();
    }
  }

  Future<void> _handleExecute(ControlEnvelope message) async {
    final module = message.payload['module'];
    final action = message.payload['action'];
    if (module is! String ||
        action is! String ||
        module.isEmpty ||
        action.isEmpty) {
      _sendError(message.id, const InvalidOperation('invalid_operation'));
      return;
    }

    if (_role == TrustedDeviceRole.client && module == _trustedDevicesModule) {
      _sendError(message.id, const InvalidOperation(_forbiddenCode));
      return;
    }

    final operation = _registry.find(module, action);
    if (operation == null) {
      _sendError(message.id, const NotFound('not_found'));
      return;
    }

    final rawArguments = message.payload['arguments'];
    if (rawArguments != null && rawArguments is! Map) {
      _sendError(
        message.id,
        const InvalidOperation('invalid_argument:arguments'),
      );
      return;
    }

    if (_active != null) {
      _sendError(message.id, const CouldNotExecute('busy'));
      return;
    }

    final arguments = rawArguments == null
        ? const <String, dynamic>{}
        : Map<String, dynamic>.from(rawArguments);
    final impactUi = message.payload['impactUi'] == true;
    final current = _ActiveOperation(id: message.id, operation: operation);
    _active = current;

    _send(ControlEnvelope(id: message.id, type: 'accepted'));
    _publish(impactUi, module, action, OperationUiPhase.started, null);

    final context = ControlOperationContext(
      arguments: ControlArguments(arguments),
      impactUi: impactUi,
      emitOutput: (stream, data) {
        _send(
          ControlEnvelope(
            id: message.id,
            type: 'output',
            payload: {'stream': stream, 'data': data},
          ),
        );
        _publish(impactUi, module, action, OperationUiPhase.output, data);
      },
      emitProgress: (percent, text) {
        final payload = <String, dynamic>{'percent': percent};
        if (text != null) payload['message'] = text;
        _send(
          ControlEnvelope(id: message.id, type: 'progress', payload: payload),
        );
        _publish(impactUi, module, action, OperationUiPhase.output, text);
      },
    );

    try {
      final result = await _run(operation, context);
      switch (result) {
        case Success<Map<String, dynamic>>(:final value):
          final rawExitCode = value['exitCode'];
          final exitCode = rawExitCode is int ? rawExitCode : 0;
          final data = Map<String, dynamic>.from(value)..remove('exitCode');
          _send(
            ControlEnvelope(
              id: message.id,
              type: 'result',
              payload: {'status': 'ok', 'exitCode': exitCode, 'data': data},
            ),
          );
          _publish(impactUi, module, action, OperationUiPhase.finished, 'ok');
        case Failure<Map<String, dynamic>>(:final error):
          _sendError(message.id, error);
          _publish(
            impactUi,
            module,
            action,
            OperationUiPhase.finished,
            error.code,
          );
      }
    } finally {
      if (identical(_active, current)) _active = null;
    }
  }

  Future<void> _handleCancel(ControlEnvelope message) async {
    final target = message.payload['target'];
    final artifacts = _artifacts;
    if (target is String &&
        artifacts != null &&
        _artifactTransfers.contains(target)) {
      final aborted = await artifacts.abort(target);
      _artifactTransfers.remove(target);
      final error = aborted.errorOrNull;
      if (error != null) {
        _sendError(message.id, error);
        return;
      }
      _send(
        ControlEnvelope(
          id: message.id,
          type: 'cancelled',
          payload: {'target': target},
        ),
      );
      return;
    }

    final active = _active;
    if (target is String && active != null && active.id == target) {
      active.operation.cancel();
      _send(
        ControlEnvelope(
          id: message.id,
          type: 'cancelled',
          payload: {'target': target},
        ),
      );
      return;
    }
    _sendError(message.id, const NotFound('not_found'));
  }

  Future<void> _handleArtifactList(ControlEnvelope message) async {
    final artifacts = _artifacts;
    if (artifacts == null) {
      _sendError(message.id, const InvalidOperation('artifact_unavailable'));
      return;
    }
    final result = await artifacts.list();
    switch (result) {
      case Success<List<ArtifactDescriptor>>(:final value):
        _send(
          ControlEnvelope(
            id: message.id,
            type: 'result',
            payload: {
              'artifacts': [
                for (final descriptor in value) descriptor.toJson(),
              ],
            },
          ),
        );
      case Failure<List<ArtifactDescriptor>>(:final error):
        _sendError(message.id, error);
    }
  }

  Future<void> _handleArtifactGet(ControlEnvelope message) async {
    final artifacts = _artifacts;
    if (artifacts == null) {
      _sendError(message.id, const InvalidOperation('artifact_unavailable'));
      return;
    }
    // El sobre aplana el payload y `id` está reservado para la correlación. Por
    // eso `artifact.get` acepta `artifactId`; si no viene, el `id` del sobre es
    // el id del artefacto (el cliente no puede usar ambos a la vez).
    final payloadId = message.payload['artifactId'];
    final id = payloadId is String && payloadId.trim().isNotEmpty
        ? payloadId.trim()
        : message.id.trim();
    if (id.isEmpty) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }

    final opened = await artifacts.openDownload(id);
    if (opened is Failure<DownloadHandle>) {
      _sendError(message.id, opened.error);
      return;
    }
    final handle = (opened as Success<DownloadHandle>).value;
    _artifactTransfers.add(handle.transferId);
    _send(
      ControlEnvelope(
        id: message.id,
        type: 'accepted',
        payload: {'transferId': handle.transferId, 'total': handle.totalChunks},
      ),
    );

    for (var index = 0; index < handle.totalChunks; index++) {
      final chunk = await artifacts.readChunk(handle.transferId, index);
      if (chunk is Failure<List<int>>) {
        await artifacts.abort(handle.transferId);
        _artifactTransfers.remove(handle.transferId);
        _sendError(message.id, chunk.error);
        return;
      }
      _send(
        ControlEnvelope(
          id: message.id,
          type: 'artifact.data',
          payload: {
            'transferId': handle.transferId,
            'index': index,
            'total': handle.totalChunks,
            'data': base64Encode((chunk as Success<List<int>>).value),
          },
        ),
      );
    }

    // `abort` es la única forma del contrato de soltar el lease; en una
    // descarga completa solo lo libera (no hay archivo parcial que borrar).
    await artifacts.abort(handle.transferId);
    _artifactTransfers.remove(handle.transferId);
    final descriptor = handle.descriptor;
    _send(
      ControlEnvelope(
        id: message.id,
        type: 'artifact.done',
        payload: {
          // `id` no puede ir en el payload: el sobre lo usa para correlacionar.
          'artifactId': descriptor.id,
          'sha256': descriptor.sha256,
          'size': descriptor.size,
        },
      ),
    );
  }

  Future<void> _handleArtifactPutBegin(ControlEnvelope message) async {
    final artifacts = _artifacts;
    if (artifacts == null) {
      _sendError(message.id, const InvalidOperation('artifact_unavailable'));
      return;
    }
    final name = message.payload['name'];
    final size = message.payload['size'];
    final sha256 = message.payload['sha256'];
    if (name is! String || size is! int || sha256 is! String) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }

    final begun = await artifacts.beginUpload(
      name: name,
      size: size,
      sha256: sha256,
    );
    if (begun is Failure<UploadHandle>) {
      _sendError(message.id, begun.error);
      return;
    }
    final handle = (begun as Success<UploadHandle>).value;
    _artifactTransfers.add(handle.transferId);
    _send(
      ControlEnvelope(
        id: message.id,
        type: 'accepted',
        payload: {
          'transferId': handle.transferId,
          'artifactId': handle.artifactId,
        },
      ),
    );
  }

  Future<void> _handleArtifactPutChunk(ControlEnvelope message) async {
    final artifacts = _artifacts;
    if (artifacts == null) {
      _sendError(message.id, const InvalidOperation('artifact_unavailable'));
      return;
    }
    final transferId = message.payload['transferId'];
    final index = message.payload['index'];
    final data = message.payload['data'];
    if (transferId is! String || index is! int || data is! String) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }

    final List<int> bytes;
    try {
      bytes = base64Decode(data);
    } on FormatException {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }
    if (bytes.length > artifactChunkSize) {
      _sendError(message.id, const InvalidOperation('artifact_invalid_chunk'));
      return;
    }

    final appended = await artifacts.appendChunk(transferId, index, bytes);
    final error = appended.errorOrNull;
    if (error != null) {
      _sendError(message.id, error);
      return;
    }
    _send(
      ControlEnvelope(
        id: message.id,
        type: 'artifact.ack',
        payload: {'transferId': transferId, 'index': index},
      ),
    );
  }

  Future<void> _handleArtifactPutEnd(ControlEnvelope message) async {
    final artifacts = _artifacts;
    if (artifacts == null) {
      _sendError(message.id, const InvalidOperation('artifact_unavailable'));
      return;
    }
    final transferId = message.payload['transferId'];
    if (transferId is! String || transferId.trim().isEmpty) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }

    final finished = await artifacts.finishUpload(transferId.trim());
    _artifactTransfers.remove(transferId.trim());
    if (finished is Failure<ArtifactDescriptor>) {
      _sendError(message.id, finished.error);
      return;
    }
    final descriptor = (finished as Success<ArtifactDescriptor>).value;
    _send(
      ControlEnvelope(
        id: message.id,
        type: 'result',
        payload: {'artifact': descriptor.toJson()},
      ),
    );
  }

  Future<void> _handleArtifactAbort(ControlEnvelope message) async {
    final artifacts = _artifacts;
    if (artifacts == null) {
      _sendError(message.id, const InvalidOperation('artifact_unavailable'));
      return;
    }
    final transferId = message.payload['transferId'];
    if (transferId is! String || transferId.trim().isEmpty) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }

    final aborted = await artifacts.abort(transferId.trim());
    _artifactTransfers.remove(transferId.trim());
    final error = aborted.errorOrNull;
    if (error != null) {
      _sendError(message.id, error);
      return;
    }
    _send(
      ControlEnvelope(
        id: message.id,
        type: 'cancelled',
        payload: {'target': transferId.trim()},
      ),
    );
  }

  Future<void> _handleUiOpen(ControlEnvelope message) async {
    final screen = message.payload['screen'];
    if (screen is! String || screen.isEmpty) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }
    if (_role == TrustedDeviceRole.client && screen == _trustedDevicesModule) {
      _sendError(message.id, const InvalidOperation(_forbiddenCode));
      return;
    }
    final remoteUi = _remoteUi;
    if (remoteUi == null) {
      _sendError(message.id, const NotFound('not_found'));
      return;
    }

    final outcome = await remoteUi.open(sessionId: sessionId, screen: screen);
    _sendUiOutcome(message.id, outcome);
  }

  Future<void> _handleUiNavigate(ControlEnvelope message) async {
    final target = message.payload['target'];
    if (target is! String || target.isEmpty) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }
    if (_role == TrustedDeviceRole.client && target == _trustedDevicesModule) {
      _sendError(message.id, const InvalidOperation(_forbiddenCode));
      return;
    }
    final remoteUi = _remoteUi;
    if (remoteUi == null) {
      _sendError(message.id, const NotFound('not_found'));
      return;
    }

    final outcome = await remoteUi.open(sessionId: sessionId, screen: target);
    _sendUiOutcome(message.id, outcome);
  }

  Future<void> _handleUiEvent(ControlEnvelope message) async {
    final screen = message.payload['screen'];
    if (_role == TrustedDeviceRole.client &&
        screen is String &&
        screen == _trustedDevicesModule) {
      _sendError(message.id, const InvalidOperation(_forbiddenCode));
      return;
    }
    final remoteUi = _remoteUi;
    if (remoteUi == null) {
      _sendError(message.id, const NotFound('not_found'));
      return;
    }
    final node = message.payload['node'];
    final event = message.payload['event'];
    final revision = message.payload['revision'];
    if (screen is! String ||
        screen.isEmpty ||
        event is! String ||
        event.isEmpty ||
        (node != null && node is! String) ||
        (revision != null && revision is! int)) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }

    final outcome = await remoteUi.event(
      sessionId: sessionId,
      screen: screen,
      event: UiEvent(
        node: node as String?,
        event: event,
        value: message.payload['value'],
      ),
      revision: revision as int?,
      requestId: message.id,
    );
    _sendUiOutcome(message.id, outcome);
  }

  void _handleUiClose() {
    _remoteUi?.close(sessionId);
  }

  void _sendUiOutcome(String id, UiOutcome outcome) {
    final error = outcome.error;
    if (error != null) {
      _sendError(id, error);
      return;
    }
    for (final reply in outcome.replies) {
      final payload = Map<String, dynamic>.from(reply.payload);
      if (_role == TrustedDeviceRole.client && reply.type == 'ui.screen') {
        _sanitizeClientScreen(payload);
      }
      _send(ControlEnvelope(id: id, type: reply.type, payload: payload));
    }
  }

  void _handleRemoteUiOutbound(UiOutbound outbound) {
    if (_role == TrustedDeviceRole.client && _isForbiddenOutbound(outbound)) {
      return;
    }
    final payload = Map<String, dynamic>.from(outbound.payload);
    if (_role == TrustedDeviceRole.client && outbound.type == 'ui.screen') {
      _sanitizeClientScreen(payload);
    }
    _send(
      ControlEnvelope(id: outbound.id, type: outbound.type, payload: payload),
    );
  }

  /// Quita `trusted_devices` de una pantalla que se entrega a un cliente.
  ///
  /// El catálogo y el `nav` se filtran en el servidor de control, pero el
  /// cuerpo de `home` también arma botones de navegación a partir de todos los
  /// módulos. Se eliminan los nodos con `action.target = trusted_devices` y se
  /// corrige el contador de módulos si estaba presente.
  static void _sanitizeClientScreen(Map<String, dynamic> payload) {
    final screen = payload['screen'];
    if (screen is! Map) return;
    final cleaned = Map<String, dynamic>.from(screen);

    final nav = cleaned['nav'];
    if (nav is List) {
      cleaned['nav'] = <Object?>[
        for (final item in nav)
          if (!(item is Map && item['id'] == _trustedDevicesModule)) item,
      ];
    }

    var removed = 0;
    Object? filter(Object? node) {
      if (node is! Map) return node;
      final copy = Map<String, dynamic>.from(node);
      final action = copy['action'];
      if (action is Map &&
          action['type'] == 'navigate' &&
          action['target'] == _trustedDevicesModule) {
        removed++;
        return null;
      }
      final children = copy['children'];
      if (children is List) {
        final filtered = <Object?>[];
        for (final child in children) {
          final result = filter(child);
          if (result != null) filtered.add(result);
        }
        copy['children'] = filtered;
      }
      return copy;
    }

    final root = cleaned['root'];
    if (root is Map) {
      cleaned['root'] = filter(root) ?? root;
    }
    if (removed > 0) {
      cleaned['root'] = _decrementModuleCount(cleaned['root'], removed);
    }
    payload['screen'] = cleaned;
  }

  static Object? _decrementModuleCount(Object? node, int removed) {
    if (node is! Map) return node;
    final copy = Map<String, dynamic>.from(node);
    if (copy['id'] == 'modules') {
      final props = copy['props'];
      if (props is Map) {
        final value = int.tryParse('${props['value']}');
        if (value != null && value > removed) {
          final updated = Map<String, dynamic>.from(props);
          updated['value'] = '${value - removed}';
          copy['props'] = updated;
        }
      }
    }
    final children = copy['children'];
    if (children is List) {
      copy['children'] = <Object?>[
        for (final child in children) _decrementModuleCount(child, removed),
      ];
    }
    return copy;
  }

  static bool _isForbiddenOutbound(UiOutbound outbound) {
    if (outbound.type == 'ui.screen') {
      final screen = outbound.payload['screen'];
      return screen is Map && screen['id'] == _trustedDevicesModule;
    }
    if (outbound.type == 'ui.patch') {
      return outbound.payload['screen'] == _trustedDevicesModule;
    }
    return false;
  }

  Future<Result<Map<String, dynamic>>> _run(
    IControlOperation operation,
    ControlOperationContext context,
  ) async {
    try {
      return await operation.execute(context);
    } catch (error) {
      return Failure(UnexpectedError('$error'));
    }
  }

  void _sendHello(ControlEnvelope message, {Map<String, dynamic>? ack}) {
    final remoteUi = _remoteUi;
    final restrict = _role == TrustedDeviceRole.client;
    final payload = <String, dynamic>{
      'protocol': 'dry-devil-control',
      'version': 1,
      'device': Platform.localHostname,
      'modules': [
        for (final module in _registry.catalog())
          if (!restrict || module.id != _trustedDevicesModule) module.id,
      ],
    };
    if (remoteUi != null) {
      payload['capabilities'] = ['ui'];
      payload['ui'] = {
        'screens': [
          for (final screen in remoteUi.screenCatalog)
            if (!restrict || screen['id'] != _trustedDevicesModule) screen,
        ],
      };
    }
    if (_trustGate != null) {
      payload['trusted'] = _authenticated;
      payload['role'] = _role.wireName;
    }
    if (ack != null) {
      payload['auth'] = ack;
    }
    _send(ControlEnvelope(id: message.id, type: 'hello', payload: payload));
  }

  void _sendCatalog(ControlEnvelope message) {
    final restrict = _role == TrustedDeviceRole.client;
    _send(
      ControlEnvelope(
        id: message.id,
        type: 'catalog',
        payload: {
          'modules': [
            for (final module in _registry.catalog())
              if (!restrict || module.id != _trustedDevicesModule)
                module.toJson(),
          ],
        },
      ),
    );
  }

  void _sendError(String id, AppError error) {
    _send(
      ControlEnvelope(
        id: id,
        type: 'error',
        payload: {'code': error.code, 'message': error.message},
      ),
    );
  }

  void _publish(
    bool impactUi,
    String module,
    String action,
    OperationUiPhase phase,
    String? data,
  ) {
    if (!impactUi) return;
    _uiBus.publish(
      OperationUiEvent(
        module: module,
        action: action,
        phase: phase,
        data: data,
      ),
    );
  }

  void _send(ControlEnvelope envelope) {
    if (_closing) return;
    final line = _codec.encode(envelope);
    _writeQueue = _writeQueue.then((_) async {
      try {
        await _channel.sendLine(line);
      } catch (_) {
        // A broken pipe must not poison the queued writes: without this catch
        // every later reply (hello, ui.screen, ui.patch) would be skipped and
        // the client would look frozen.
      }
    });
  }

  String _messageId(String line) {
    final decoded = _codec.decodeObject(line);
    if (decoded is Success<Map<String, dynamic>>) {
      final id = decoded.value['id'];
      if (id is String) return id;
    }
    return '';
  }

  static List<int>? _decodeBase64(String value) {
    try {
      return base64Decode(value);
    } on FormatException {
      return null;
    }
  }

  Future<void> _ignore<T>(Future<T> future) async {
    try {
      await future;
    } catch (_) {
      return;
    }
  }
}

final class _ActiveOperation {
  const _ActiveOperation({required this.id, required this.operation});

  final String id;
  final IControlOperation operation;
}
