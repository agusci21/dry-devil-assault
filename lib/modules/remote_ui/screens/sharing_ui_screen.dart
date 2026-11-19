// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/i_hashcat_service.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_output.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/i_add_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/input_output/add_peer/add_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/input_output/add_peer/add_peer_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/i_export_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/i_fetch_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/input_output/fetch_bundle/fetch_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/input_output/fetch_bundle/fetch_bundle_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/i_import_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/i_list_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/input_output/list_bundles/list_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/input_output/list_bundles/list_bundles_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/i_list_cracked_networks_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/input_output/list_cracked_networks/list_cracked_networks_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/input_output/list_cracked_networks/list_cracked_networks_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/i_list_incoming_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/i_list_peers_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/input_output/list_peers/list_peers_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/input_output/list_peers/list_peers_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/i_list_remote_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/input_output/list_remote_bundles/list_remote_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/input_output/list_remote_bundles/list_remote_bundles_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/i_ping_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/input_output/ping_peer/ping_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/input_output/ping_peer/ping_peer_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/i_remove_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/input_output/remove_peer/remove_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/input_output/remove_peer/remove_peer_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/i_send_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/input_output/send_bundle/send_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/input_output/send_bundle/send_bundle_output.dart';
import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/services/peer/input_output/peer_models.dart';

/// Mutable server-side state of the remote sharing screen.
///
/// Only presentation state lives here: every read/write goes through a sharing
/// use case, so the daemon builds the same screen without importing Flutter.
final class SharingUiState {
  /// Visible tab: `export`, `import`, `peers` or `results`.
  String tab = 'export';

  SharingExportSource source = SharingExportSource.handshake;

  /// Id of the selected export item (`handshake.id` or `job.id`).
  String? selectedExportId;
  bool includeCaptures = false;
  bool encrypt = true;
  String passphrase = '';
  String importPassphrase = '';
  String pairingUri = '';
  String peerHost = '';
  int? peerPort;

  /// Bearer token typed by the operator. Only kept server-side: the screen
  /// never re-sends it.
  String peerToken = '';
  String peerLabel = '';
  bool peerTls = false;

  /// Id of the peer whose remote/local bundles are shown.
  String? selectedPeerId;
  bool busy = false;
  String message = '';
  String notice = '';

  List<HandshakeRecord> handshakes = const <HandshakeRecord>[];
  List<HashcatJob> jobs = const <HashcatJob>[];
  List<IncomingBundleFile> incoming = const <IncomingBundleFile>[];
  List<SharingPeer> peers = const <SharingPeer>[];
  List<RemoteArtifact> remote = const <RemoteArtifact>[];
  List<SharingBundle> bundles = const <SharingBundle>[];
  List<CrackedNetwork> results = const <CrackedNetwork>[];

  /// `hashKey` of the recovered networks whose password is shown in clear.
  final Set<String> revealed = <String>{};

  ExportBundleSuccess? lastExport;
  ImportBundleSuccess? lastImport;
}

/// Remote sharing screen: export/import `.ddshare` bundles, peer book and
/// recovered passwords.
final class SharingUiScreen implements IUiScreenDefinition {
  SharingUiScreen({
    required IExportBundleUseCase exportBundle,
    required IImportBundleUseCase importBundle,
    required IListIncomingBundlesUseCase listIncoming,
    required IListBundlesUseCase listBundles,
    required IListCrackedNetworksUseCase listResults,
    required IAddPeerUseCase addPeer,
    required IListPeersUseCase listPeers,
    required IRemovePeerUseCase removePeer,
    required IPingPeerUseCase pingPeer,
    required ISendBundleUseCase sendBundle,
    required IListRemoteBundlesUseCase listRemoteBundles,
    required IFetchBundleUseCase fetchBundle,
    required IHandshakeHistoryService handshakes,
    required IHashcatService hashcat,
  }) : _exportBundle = exportBundle,
       _importBundle = importBundle,
       _listIncoming = listIncoming,
       _listBundles = listBundles,
       _listResults = listResults,
       _addPeer = addPeer,
       _listPeers = listPeers,
       _removePeer = removePeer,
       _pingPeer = pingPeer,
       _sendBundle = sendBundle,
       _listRemoteBundles = listRemoteBundles,
       _fetchBundle = fetchBundle,
       _handshakes = handshakes,
       _hashcat = hashcat;

  static const int _maxHandshakes = 20;
  static const int _maxJobs = 20;
  static const int _maxIncoming = 20;
  static const int _maxPeers = 10;
  static const int _maxRemote = 20;
  static const int _maxBundles = 20;
  static const int _maxResults = 30;

  /// Fields that carry secrets never echo their value back to the client.
  static const String _secretHint = 'Se guarda en el servidor; no se reenvía';

  final IExportBundleUseCase _exportBundle;
  final IImportBundleUseCase _importBundle;
  final IListIncomingBundlesUseCase _listIncoming;
  final IListBundlesUseCase _listBundles;
  final IListCrackedNetworksUseCase _listResults;
  final IAddPeerUseCase _addPeer;
  final IListPeersUseCase _listPeers;
  final IRemovePeerUseCase _removePeer;
  final IPingPeerUseCase _pingPeer;
  final ISendBundleUseCase _sendBundle;
  final IListRemoteBundlesUseCase _listRemoteBundles;
  final IFetchBundleUseCase _fetchBundle;
  final IHandshakeHistoryService _handshakes;
  final IHashcatService _hashcat;

  @override
  String get id => 'sharing';

  @override
  String get title => 'Compartir';

  @override
  Object createState() => SharingUiState();

  @override
  Future<void> initialize(Object rawState) async {
    if (rawState is! SharingUiState) return;
    final state = rawState;
    await Future.wait<void>([
      _loadHandshakes(state),
      _loadJobs(state),
      _loadIncoming(state),
      _loadPeers(state),
      _loadBundles(state),
      _loadResults(state),
    ]);
  }

  @override
  bool isBusy(Object rawState) => rawState is SharingUiState && rawState.busy;

  @override
  UiScreen build(Object rawState) {
    final state = rawState as SharingUiState;
    return UiScreen(
      id: id,
      title: title,
      revision: 0,
      root: UiNode(
        type: 'screen',
        children: [
          UiNode(
            type: 'header',
            props: {
              'title': title,
              'subtitle': 'Paquetes .ddshare entre equipos',
            },
          ),
          _tabs(state),
          if (state.busy)
            const UiNode(
              id: 'sharing-busy',
              type: 'progress',
              props: {'label': 'Trabajando…', 'indeterminate': true},
            ),
          if (state.notice.isNotEmpty)
            UiNode(
              id: 'sharing-notice',
              type: 'alert',
              props: {'severity': 'info', 'message': state.notice},
            ),
          if (state.message.isNotEmpty)
            UiNode(
              id: 'sharing-message',
              type: 'alert',
              props: {'severity': 'error', 'message': state.message},
            ),
          ..._tabContent(state),
        ],
      ),
    );
  }

  @override
  Future<UiReduceResult> reduce(
    Object rawState,
    UiEvent event,
    UiScreenContext context,
  ) async {
    if (rawState is! SharingUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    final state = rawState;
    final node = event.node;
    if (node == null) return _invalid(state);

    switch (node) {
      case 'tab-export':
      case 'tab-import':
      case 'tab-peers':
      case 'tab-results':
        if (event.event != 'press') return _invalid(state);
        state
          ..tab = node.substring('tab-'.length)
          ..message = ''
          ..notice = '';
        return _result(state);

      case 'source-handshake':
        if (event.event != 'press') return _invalid(state);
        state
          ..source = SharingExportSource.handshake
          ..selectedExportId = null;
        return _result(state);

      case 'source-hashcat':
        if (event.event != 'press') return _invalid(state);
        state
          ..source = SharingExportSource.hashcat
          ..selectedExportId = null;
        return _result(state);

      case 'toggle-captures':
        if (event.event != 'press') return _invalid(state);
        final capturesValue = event.value;
        state.includeCaptures = capturesValue is bool
            ? capturesValue
            : !state.includeCaptures;
        return _result(state);

      case 'toggle-encrypt':
        if (event.event != 'press') return _invalid(state);
        final encryptValue = event.value;
        state.encrypt = encryptValue is bool ? encryptValue : !state.encrypt;
        if (!state.encrypt) state.passphrase = '';
        return _result(state);

      case 'passphrase':
        if (event.event != 'change') return _invalid(state);
        state.passphrase = event.value?.toString() ?? '';
        return _result(state);

      case 'import-passphrase':
        if (event.event != 'change') return _invalid(state);
        state.importPassphrase = event.value?.toString() ?? '';
        return _result(state);

      case 'pairing-uri':
        if (event.event != 'change') return _invalid(state);
        state.pairingUri = event.value?.toString() ?? '';
        return _result(state);

      case 'peer-host':
        if (event.event != 'change') return _invalid(state);
        state.peerHost = event.value?.toString() ?? '';
        return _result(state);

      case 'peer-port':
        if (event.event != 'change') return _invalid(state);
        final portValue = event.value;
        state.peerPort = portValue is int
            ? portValue
            : int.tryParse(portValue?.toString() ?? '');
        return _result(state);

      case 'peer-token':
        if (event.event != 'change') return _invalid(state);
        state.peerToken = event.value?.toString() ?? '';
        return _result(state);

      case 'peer-label':
        if (event.event != 'change') return _invalid(state);
        state.peerLabel = event.value?.toString() ?? '';
        return _result(state);

      case 'peer-tls':
        if (event.event != 'press') return _invalid(state);
        final tlsValue = event.value;
        state.peerTls = tlsValue is bool ? tlsValue : !state.peerTls;
        return _result(state);

      case 'export-run':
        if (event.event != 'press') return _invalid(state);
        return _export(state);

      case 'import-refresh':
        if (event.event != 'press') return _invalid(state);
        return _refreshIncoming(state);

      case 'peer-add':
        if (event.event != 'press') return _invalid(state);
        return _runAddPeer(state);

      case 'peers-refresh':
        if (event.event != 'press') return _invalid(state);
        return _refreshPeers(state);

      case 'results-refresh':
        if (event.event != 'press') return _invalid(state);
        return _refreshResults(state);
    }

    if (event.event != 'press') return _invalid(state);

    if (node.startsWith('item:')) {
      return _selectItem(state, node.substring('item:'.length));
    }
    if (node.startsWith('import:')) {
      return _import(state, node.substring('import:'.length));
    }
    if (node.startsWith('peer-ping:')) {
      return _runPingPeer(state, node.substring('peer-ping:'.length));
    }
    if (node.startsWith('peer-forget:')) {
      return _runRemovePeer(state, node.substring('peer-forget:'.length));
    }
    if (node.startsWith('peer-bundles:')) {
      return _listPeerBundles(state, node.substring('peer-bundles:'.length));
    }
    if (node.startsWith('fetch:')) {
      return _runFetch(state, node.substring('fetch:'.length));
    }
    if (node.startsWith('send:')) {
      return _runSend(state, node.substring('send:'.length));
    }
    if (node.startsWith('reveal:')) {
      return _reveal(state, node.substring('reveal:'.length));
    }
    return _invalid(state);
  }

  // ---------------------------------------------------------------------
  // Builders
  // ---------------------------------------------------------------------

  UiNode _tabs(SharingUiState state) {
    return UiNode(
      type: 'actions',
      children: [
        _tabButton(state, 'tab-export', 'Exportar', 'export'),
        _tabButton(state, 'tab-import', 'Importar', 'import'),
        _tabButton(state, 'tab-peers', 'Equipos', 'peers'),
        _tabButton(state, 'tab-results', 'Resultados', 'results'),
      ],
    );
  }

  UiNode _tabButton(SharingUiState state, String id, String label, String tab) {
    return UiNode(
      id: id,
      type: 'button',
      props: {
        'label': label,
        'style': state.tab == tab ? 'primary' : 'secondary',
      },
      action: const UiAction(type: 'event', event: 'press'),
    );
  }

  List<UiNode> _tabContent(SharingUiState state) {
    return switch (state.tab) {
      'import' => [_importSection(state)],
      'peers' => _peersSections(state),
      'results' => [_resultsSection(state)],
      _ => [_exportSection(state)],
    };
  }

  UiNode _exportSection(SharingUiState state) {
    final items = _exportItems(state);
    final selected = state.selectedExportId;
    return UiNode(
      type: 'section',
      props: {'title': 'Paquete a exportar'},
      children: [
        UiNode(
          type: 'actions',
          children: [
            _sourceButton(
              state,
              'source-handshake',
              'Handshake',
              SharingExportSource.handshake,
            ),
            _sourceButton(
              state,
              'source-hashcat',
              'Hashcat',
              SharingExportSource.hashcat,
            ),
          ],
        ),
        if (items.isEmpty)
          UiNode(
            id: 'sharing-export-empty',
            type: 'text',
            props: {
              'text': state.source == SharingExportSource.handshake
                  ? 'No hay capturas guardadas para exportar.'
                  : 'No hay trabajos de hashcat para exportar.',
            },
          )
        else
          for (final item in items)
            UiNode(
              id: 'item:${item.$1}',
              type: 'button',
              props: {
                'label': item.$2,
                'style': selected == item.$1 ? 'primary' : 'secondary',
              },
              action: const UiAction(type: 'event', event: 'press'),
            ),
        UiNode(
          type: 'actions',
          children: [
            _button(
              'toggle-captures',
              'Incluir captura cruda: ${state.includeCaptures ? 'sí' : 'no'}',
            ),
            _button('toggle-encrypt', 'Cifrar: ${state.encrypt ? 'sí' : 'no'}'),
          ],
        ),
        if (state.encrypt) _secretField('passphrase', 'Contraseña'),
        _button(
          'export-run',
          'Exportar paquete',
          style: 'primary',
          enabled:
              selected != null &&
              items.any((item) => item.$1 == selected) &&
              !state.busy,
        ),
        if (state.lastExport != null) ..._lastExportNodes(state.lastExport!),
      ],
    );
  }

  UiNode _importSection(SharingUiState state) {
    final files = state.incoming;
    return UiNode(
      type: 'section',
      props: {'title': 'Bandeja de entrada'},
      children: [
        _secretField('import-passphrase', 'Contraseña'),
        _button('import-refresh', 'Actualizar bandeja', enabled: !state.busy),
        if (files.isEmpty)
          const UiNode(
            id: 'sharing-import-empty',
            type: 'text',
            props: {
              'text':
                  'La bandeja de entrada está vacía. Subí paquetes .ddshare '
                  'por la API web (HTTP).',
            },
          )
        else
          for (final file in files) ...[
            _info(
              'incoming:${_importToken(file)}',
              file.name,
              '${Format.bytes(file.sizeBytes)} · '
                  '${Format.dateTime(file.modifiedAt)}',
            ),
            _button(
              'import:${_importToken(file)}',
              'Importar',
              enabled: !state.busy,
            ),
          ],
        if (state.lastImport != null) ...[
          _info(
            'sharing-import-captures',
            'Capturas',
            '${state.lastImport!.captures}',
          ),
          _info('sharing-import-keys', 'Claves', '${state.lastImport!.keys}'),
          _info('sharing-import-jobs', 'Jobs', '${state.lastImport!.jobs}'),
          _info(
            'sharing-import-skipped',
            'Omitidos',
            '${state.lastImport!.skipped}',
          ),
        ],
      ],
    );
  }

  List<UiNode> _peersSections(SharingUiState state) {
    final peer = _peerById(state, state.selectedPeerId);
    return [
      UiNode(
        type: 'section',
        props: {'title': 'Equipos emparejados'},
        children: [
          _textField(
            'pairing-uri',
            'Enlace de pareo',
            state.pairingUri,
            hint: 'drydevil://pair?...',
          ),
          _textField('peer-host', 'Host o IP', state.peerHost),
          _integerField('peer-port', 'Puerto', state.peerPort),
          _secretField('peer-token', 'Token'),
          _textField('peer-label', 'Etiqueta', state.peerLabel),
          _button(
            'peer-tls',
            'TLS: ${state.peerTls ? 'sí' : 'no'}',
            style: state.peerTls ? 'primary' : 'secondary',
          ),
          _button(
            'peer-add',
            'Agregar equipo',
            style: 'primary',
            enabled: !state.busy,
          ),
          if (state.peers.isEmpty)
            const UiNode(
              id: 'sharing-peers-empty',
              type: 'text',
              props: {'text': 'Sin equipos en la libreta.'},
            )
          else
            for (final entry in state.peers) ...[
              _info('peer:${entry.id}', entry.displayLabel, _peerDetail(entry)),
              UiNode(
                type: 'actions',
                children: [
                  _button(
                    'peer-ping:${entry.id}',
                    'Ping',
                    enabled: !state.busy,
                  ),
                  _button(
                    'peer-bundles:${entry.id}',
                    'Paquetes',
                    style: peer?.id == entry.id ? 'primary' : 'secondary',
                    enabled: !state.busy,
                  ),
                  _button(
                    'peer-forget:${entry.id}',
                    'Olvidar',
                    style: 'danger',
                    enabled: !state.busy,
                  ),
                ],
              ),
            ],
          _button('peers-refresh', 'Actualizar equipos', enabled: !state.busy),
        ],
      ),
      if (peer != null)
        UiNode(
          type: 'section',
          props: {'title': 'Paquetes de ${peer.displayLabel}'},
          children: [
            if (state.remote.isEmpty)
              const UiNode(
                id: 'sharing-remote-empty',
                type: 'text',
                props: {'text': 'Sin paquetes anunciados.'},
              )
            else
              for (final artifact in state.remote) ...[
                _info(
                  'remote:${artifact.id}',
                  artifact.name,
                  '${Format.bytes(artifact.size)} · '
                      '${Format.dateTime(artifact.createdAt)}',
                ),
                _button(
                  'fetch:${artifact.id}',
                  'Descargar e importar',
                  enabled: !state.busy,
                ),
              ],
          ],
        ),
      if (peer != null)
        UiNode(
          type: 'section',
          props: {'title': 'Paquetes locales'},
          children: [
            if (state.bundles.isEmpty)
              const UiNode(
                id: 'sharing-bundles-empty',
                type: 'text',
                props: {'text': 'No hay paquetes locales.'},
              )
            else
              for (final bundle in state.bundles) ...[
                _info(
                  'bundle:${bundle.bundleId}',
                  _bundleLabel(bundle),
                  _bundleDetail(bundle),
                ),
                _button(
                  'send:${bundle.bundleId}',
                  'Enviar',
                  enabled: !state.busy,
                ),
              ],
          ],
        ),
    ];
  }

  UiNode _resultsSection(SharingUiState state) {
    final networks = state.results;
    return UiNode(
      type: 'section',
      props: {'title': 'Redes recuperadas'},
      children: [
        _button(
          'results-refresh',
          'Actualizar resultados',
          enabled: !state.busy,
        ),
        UiNode(
          id: 'sharing-results-count',
          type: 'text',
          props: {
            'text': networks.isEmpty
                ? 'Sin contraseñas recuperadas.'
                : '${networks.length} contraseñas recuperadas.',
          },
        ),
        for (final network in networks) ...[
          _info(
            'result:${network.hashKey}',
            _resultLabel(network),
            '${Format.dateTime(network.crackedAt)} · '
                '${network.sourceDeviceId}',
          ),
          _info(
            'result-key:${network.hashKey}',
            'Clave',
            state.revealed.contains(network.hashKey)
                ? network.password
                : '••••••',
          ),
          _button(
            'reveal:${network.hashKey}',
            state.revealed.contains(network.hashKey) ? 'Ocultar' : 'Mostrar',
          ),
        ],
      ],
    );
  }

  List<UiNode> _lastExportNodes(ExportBundleSuccess last) {
    return [
      _info('sharing-export-path', 'Paquete', last.path),
      _info(
        'sharing-export-size',
        'Tamaño',
        Format.bytes(last.bundle.sizeBytes),
      ),
      _info('sharing-export-captures', 'Capturas', '${last.capturesCount}'),
      _info('sharing-export-keys', 'Claves', '${last.resultsCount}'),
      const UiNode(
        id: 'sharing-export-hint',
        type: 'text',
        props: {'text': 'Descargalo desde la API web o envialo desde Equipos.'},
      ),
    ];
  }

  // ---------------------------------------------------------------------
  // Events
  // ---------------------------------------------------------------------

  UiReduceResult _selectItem(SharingUiState state, String id) {
    final items = _exportItems(state);
    if (id.isEmpty || !items.any((item) => item.$1 == id)) {
      return _selectionMissing(state);
    }
    state.selectedExportId = id;
    return _result(state);
  }

  Future<UiReduceResult> _export(SharingUiState state) async {
    final items = _exportItems(state);
    final id = state.selectedExportId;
    final index = id == null ? -1 : items.indexWhere((item) => item.$1 == id);
    if (index < 0) return _selectionMissing(state);
    if (state.encrypt && state.passphrase.trim().isEmpty) {
      state.message = 'Ingresá la clave o desmarcá Cifrar.';
      return UiReduceResult(
        state: state,
        screen: build(state),
        error: const InvalidOperation('sharing_passphrase_missing'),
      );
    }
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      final output = await _exportBundle.execute(
        ExportBundleInput(
          source: state.source,
          id: items[index].$1,
          includeCaptures: state.includeCaptures,
          encrypt: state.encrypt,
          passphrase: state.encrypt ? state.passphrase : null,
        ),
      );
      switch (output) {
        case ExportBundleSuccess():
          state
            ..lastExport = output
            ..notice = 'Paquete exportado.';
          await _loadBundles(state);
        case ExportBundleFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _import(SharingUiState state, String token) async {
    final file = _incomingByToken(state, token);
    if (file == null) return _selectionMissing(state);
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      final output = await _importBundle.execute(
        ImportBundleInput(
          path: file.path,
          passphrase: state.importPassphrase.isEmpty
              ? null
              : state.importPassphrase,
        ),
      );
      switch (output) {
        case ImportBundleSuccess():
          state
            ..lastImport = output
            ..notice = 'Paquete importado.';
          await _reloadAfterImport(state);
        case ImportBundleFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _runAddPeer(SharingUiState state) async {
    final uri = state.pairingUri.trim();
    final host = state.peerHost.trim();
    final token = state.peerToken.trim();
    final port = state.peerPort;
    final usesUri = uri.isNotEmpty;
    if (!usesUri && (host.isEmpty || token.isEmpty || port == null)) {
      state.message = 'Ingresá el enlace de pareo o host, puerto y token.';
      return UiReduceResult(
        state: state,
        screen: build(state),
        error: const InvalidOperation('sharing_peer_invalid'),
      );
    }
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      final output = await _addPeer.execute(
        usesUri
            ? AddPeerInput(pairingUri: uri)
            : AddPeerInput(
                host: host,
                port: port,
                token: token,
                label: state.peerLabel.trim(),
                tls: state.peerTls,
              ),
      );
      switch (output) {
        case AddPeerSuccess():
          state
            ..pairingUri = ''
            ..peerHost = ''
            ..peerPort = null
            ..peerToken = ''
            ..peerLabel = ''
            ..peerTls = false
            ..notice = 'Equipo agregado.';
          await _loadPeers(state);
        case AddPeerFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _runPingPeer(
    SharingUiState state,
    String peerId,
  ) async {
    final peer = _peerById(state, peerId);
    if (peer == null) return _selectionMissing(state);
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      final output = await _pingPeer.execute(PingPeerInput(peerId: peer.id));
      switch (output) {
        case PingPeerSuccess(:final info):
          state.notice =
              'Equipo alcanzado: ${info.deviceLabel} (v${info.version}).';
          await _loadPeers(state);
        case PingPeerFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _runRemovePeer(
    SharingUiState state,
    String peerId,
  ) async {
    final peer = _peerById(state, peerId);
    if (peer == null) return _selectionMissing(state);
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      final output = await _removePeer.execute(
        RemovePeerInput(peerId: peer.id),
      );
      switch (output) {
        case RemovePeerSuccess():
          if (state.selectedPeerId == peer.id) {
            state
              ..selectedPeerId = null
              ..remote = const <RemoteArtifact>[];
          }
          state.notice = 'Equipo olvidado.';
          await _loadPeers(state);
        case RemovePeerFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _listPeerBundles(
    SharingUiState state,
    String peerId,
  ) async {
    final peer = _peerById(state, peerId);
    if (peer == null) return _selectionMissing(state);
    state
      ..selectedPeerId = peer.id
      ..remote = const <RemoteArtifact>[]
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      await _loadRemote(state);
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _runFetch(
    SharingUiState state,
    String artifactId,
  ) async {
    final peer = _peerById(state, state.selectedPeerId);
    final artifact = _remoteById(state, artifactId);
    if (peer == null || artifact == null) return _selectionMissing(state);
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      final output = await _fetchBundle.execute(
        FetchBundleInput(
          peerId: peer.id,
          remoteId: artifact.id,
          importAfter: true,
          passphrase: state.importPassphrase.isEmpty
              ? null
              : state.importPassphrase,
        ),
      );
      switch (output) {
        case FetchBundleSuccess(:final imported):
          if (imported != null) {
            state
              ..lastImport = imported
              ..notice = 'Paquete descargado e importado.';
          } else {
            state.notice = 'Paquete descargado.';
          }
          await _loadAll(state);
        case FetchBundleFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _runSend(SharingUiState state, String bundleId) async {
    final peer = _peerById(state, state.selectedPeerId);
    final bundle = _bundleById(state, bundleId);
    if (peer == null || bundle == null) return _selectionMissing(state);
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      final output = await _sendBundle.execute(
        SendBundleInput(peerId: peer.id, bundleId: bundle.bundleId),
      );
      switch (output) {
        case SendBundleSuccess():
          state.notice = 'Paquete enviado a ${peer.displayLabel}.';
          await _loadBundles(state);
        case SendBundleFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _refreshIncoming(SharingUiState state) async {
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      await _loadIncoming(state);
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _refreshPeers(SharingUiState state) async {
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      await _loadPeers(state);
      await _loadRemote(state);
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _refreshResults(SharingUiState state) async {
    state
      ..busy = true
      ..message = ''
      ..notice = '';
    try {
      await _loadResults(state);
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  UiReduceResult _reveal(SharingUiState state, String hashKey) {
    if (hashKey.isEmpty ||
        !state.results.any((network) => network.hashKey == hashKey)) {
      return _selectionMissing(state);
    }
    if (!state.revealed.remove(hashKey)) state.revealed.add(hashKey);
    return _result(state);
  }

  // ---------------------------------------------------------------------
  // Loaders
  // ---------------------------------------------------------------------

  Future<void> _loadHandshakes(SharingUiState state) async {
    try {
      final output = await _handshakes.load(const GetHandshakeHistoryInput());
      switch (output) {
        case GetHandshakeHistorySuccess(:final records):
          state.handshakes = records
              .take(_maxHandshakes)
              .toList(growable: false);
          _pruneExportSelection(state);
        case GetHandshakeHistoryFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    }
  }

  Future<void> _loadJobs(SharingUiState state) async {
    try {
      final output = await _hashcat.loadJobs(const LoadHashcatJobsInput());
      switch (output) {
        case HashcatJobsSuccess(:final jobs):
          state.jobs = jobs.take(_maxJobs).toList(growable: false);
          _pruneExportSelection(state);
        case HashcatJobsFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    }
  }

  Future<void> _loadIncoming(SharingUiState state) async {
    try {
      final output = await _listIncoming.execute(
        const ListIncomingBundlesInput(),
      );
      switch (output) {
        case ListIncomingBundlesSuccess(:final files):
          state.incoming = files.take(_maxIncoming).toList(growable: false);
        case ListIncomingBundlesFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    }
  }

  Future<void> _loadPeers(SharingUiState state) async {
    try {
      final output = await _listPeers.execute(const ListPeersInput());
      switch (output) {
        case ListPeersSuccess(:final peers):
          state.peers = peers.take(_maxPeers).toList(growable: false);
          if (_peerById(state, state.selectedPeerId) == null) {
            state
              ..selectedPeerId = null
              ..remote = const <RemoteArtifact>[];
          }
        case ListPeersFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    }
  }

  Future<void> _loadRemote(SharingUiState state) async {
    final peer = _peerById(state, state.selectedPeerId);
    if (peer == null) {
      state.remote = const <RemoteArtifact>[];
      return;
    }
    try {
      final output = await _listRemoteBundles.execute(
        ListRemoteBundlesInput(peerId: peer.id),
      );
      switch (output) {
        case ListRemoteBundlesSuccess(:final artifacts):
          state.remote = artifacts.take(_maxRemote).toList(growable: false);
        case ListRemoteBundlesFailed(:final error):
          state
            ..remote = const <RemoteArtifact>[]
            ..message = error.message;
      }
    } catch (error) {
      state
        ..remote = const <RemoteArtifact>[]
        ..message = UnexpectedError('$error').message;
    }
  }

  Future<void> _loadBundles(SharingUiState state) async {
    try {
      final output = await _listBundles.execute(const ListBundlesInput());
      switch (output) {
        case ListBundlesSuccess(:final bundles):
          state.bundles = bundles.take(_maxBundles).toList(growable: false);
        case ListBundlesFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    }
  }

  Future<void> _loadResults(SharingUiState state) async {
    try {
      final output = await _listResults.execute(
        const ListCrackedNetworksInput(limit: _maxResults),
      );
      switch (output) {
        case ListCrackedNetworksSuccess(:final networks):
          state.results = networks.take(_maxResults).toList(growable: false);
        case ListCrackedNetworksFailed(:final error):
          state.message = error.message;
      }
    } catch (error) {
      state.message = UnexpectedError('$error').message;
    }
  }

  Future<void> _reloadAfterImport(SharingUiState state) async {
    await Future.wait<void>([
      _loadIncoming(state),
      _loadHandshakes(state),
      _loadJobs(state),
      _loadResults(state),
      _loadBundles(state),
    ]);
  }

  Future<void> _loadAll(SharingUiState state) async {
    await Future.wait<void>([
      _loadIncoming(state),
      _loadHandshakes(state),
      _loadJobs(state),
      _loadPeers(state),
      _loadBundles(state),
      _loadResults(state),
    ]);
    await _loadRemote(state);
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  List<(String, String)> _exportItems(SharingUiState state) {
    if (state.source == SharingExportSource.handshake) {
      return [
        for (final record in state.handshakes)
          (
            record.id,
            '${record.targetLabel} · '
                '${handshakeOutcomeLabel(record.outcome)} · '
                '${Format.dateTime(record.startedAt)}',
          ),
      ];
    }
    return [
      for (final job in state.jobs)
        (
          job.id,
          '${_jobLabel(job)} · ${job.status.label} · '
              '${Format.dateTime(job.createdAt)}',
        ),
    ];
  }

  String _jobLabel(HashcatJob job) {
    final label = job.targetLabel.trim();
    if (label.isNotEmpty) return label;
    final ssid = job.ssid?.trim() ?? '';
    return ssid.isEmpty ? 'Job' : ssid;
  }

  String _peerDetail(SharingPeer peer) {
    final address = peer.address?.trim() ?? '';
    final host = address.isEmpty ? '—' : address;
    final port = peer.port == null ? '' : ':${peer.port}';
    return '$host$port · visto ${Format.dateTime(peer.lastSeenAt)}';
  }

  String _bundleLabel(SharingBundle bundle) {
    final label = bundle.peerLabel?.trim() ?? '';
    return label.isEmpty ? bundle.bundleId : label;
  }

  String _bundleDetail(SharingBundle bundle) {
    return '${_bundleDirectionLabel(bundle.direction)} · '
        '${_bundleStatusLabel(bundle.status)} · '
        '${Format.bytes(bundle.sizeBytes)} · '
        '${Format.dateTime(bundle.createdAt)}';
  }

  String _bundleDirectionLabel(SharingBundleDirection direction) {
    return switch (direction) {
      SharingBundleDirection.export => 'Exportado',
      SharingBundleDirection.import => 'Importado',
    };
  }

  String _bundleStatusLabel(SharingBundleStatus status) {
    return switch (status) {
      SharingBundleStatus.pending => 'Pendiente',
      SharingBundleStatus.ready => 'Listo',
      SharingBundleStatus.failed => 'Falló',
    };
  }

  String _resultLabel(CrackedNetwork network) {
    final ssid = network.ssid?.trim() ?? '';
    final bssid = network.bssid?.trim() ?? '';
    if (ssid.isNotEmpty && bssid.isNotEmpty) return '$ssid · $bssid';
    if (ssid.isNotEmpty) return ssid;
    if (bssid.isNotEmpty) return bssid;
    return network.hashKey;
  }

  SharingPeer? _peerById(SharingUiState state, String? peerId) {
    if (peerId == null || peerId.isEmpty) return null;
    for (final peer in state.peers) {
      if (peer.id == peerId) return peer;
    }
    return null;
  }

  RemoteArtifact? _remoteById(SharingUiState state, String? artifactId) {
    if (artifactId == null || artifactId.isEmpty) return null;
    for (final artifact in state.remote) {
      if (artifact.id == artifactId) return artifact;
    }
    return null;
  }

  SharingBundle? _bundleById(SharingUiState state, String? bundleId) {
    if (bundleId == null || bundleId.isEmpty) return null;
    for (final bundle in state.bundles) {
      if (bundle.id == bundleId || bundle.bundleId == bundleId) return bundle;
    }
    return null;
  }

  void _pruneExportSelection(SharingUiState state) {
    final selected = state.selectedExportId;
    if (selected == null) return;
    if (!_exportItems(state).any((item) => item.$1 == selected)) {
      state.selectedExportId = null;
    }
  }

  /// Stable, path-safe token for an inbox file: the original path is never
  /// echoed as a node id.
  String _importToken(IncomingBundleFile file) {
    return file.path.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  IncomingBundleFile? _incomingByToken(SharingUiState state, String token) {
    if (token.isEmpty) return null;
    for (final file in state.incoming) {
      if (_importToken(file) == token) return file;
    }
    return null;
  }

  UiNode _sourceButton(
    SharingUiState state,
    String id,
    String label,
    SharingExportSource source,
  ) {
    return UiNode(
      id: id,
      type: 'button',
      props: {
        'label': label,
        'style': state.source == source ? 'primary' : 'secondary',
      },
      action: const UiAction(type: 'event', event: 'press'),
    );
  }

  UiNode _textField(String id, String label, String value, {String? hint}) {
    return UiNode(
      id: id,
      type: 'field',
      props: {'kind': 'text', 'label': label, 'value': value, 'hint': ?hint},
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _integerField(String id, String label, int? value) {
    return UiNode(
      id: id,
      type: 'field',
      props: {'kind': 'integer', 'label': label, 'value': value},
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _secretField(String id, String label) {
    return UiNode(
      id: id,
      type: 'field',
      props: {'kind': 'text', 'label': label, 'value': '', 'hint': _secretHint},
      action: const UiAction(type: 'event', event: 'change'),
    );
  }

  UiNode _info(String id, String label, String value) {
    return UiNode(
      id: id,
      type: 'info',
      props: {'label': label, 'value': value},
    );
  }

  UiNode _button(
    String id,
    String label, {
    String style = 'secondary',
    bool enabled = true,
  }) {
    return UiNode(
      id: id,
      type: 'button',
      props: {'label': label, 'style': style, 'enabled': enabled},
      action: const UiAction(type: 'event', event: 'press'),
    );
  }

  UiReduceResult _result(SharingUiState state) {
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _selectionMissing(SharingUiState state) {
    state.message = 'Seleccioná un elemento de la lista.';
    return UiReduceResult(
      state: state,
      screen: build(state),
      error: const InvalidOperation('sharing_selection_missing'),
    );
  }

  UiReduceResult _invalid(SharingUiState state) {
    return UiReduceResult(
      state: state,
      screen: build(state),
      error: const InvalidOperation('invalid_event'),
    );
  }
}
