import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/i_hashcat_service.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_output.dart';
import 'package:dry_devil/modules/sharing/components/sharing_panel/cubit/sharing_state.dart';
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

/// Coordina exportar, importar, pares y resultados de una auditoría.
///
/// No lee archivos ni construye payloads: cada acción invoca el caso de uso
/// correspondiente y mapea su `Success`/`Failed` al estado. Los secretos
/// (passphrase y token) solo se pasan al caso de uso y nunca se registran.
final class SharingCubit extends Cubit<SharingState> {
  SharingCubit({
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
    required IHandshakeHistoryService history,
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
       _history = history,
       _hashcat = hashcat,
       super(const SharingState.initial());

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
  final IHandshakeHistoryService _history;
  final IHashcatService _hashcat;

  /// Carga las seis fuentes en paralelo; un fallo no cancela las demás.
  Future<void> load() async {
    if (state.loading) return;
    _emit(state.copyWith(loading: true, error: null, notice: null));

    final responses = await Future.wait<Object>([
      _history.load(const GetHandshakeHistoryInput()),
      _hashcat.loadJobs(const LoadHashcatJobsInput()),
      _listIncoming.execute(const ListIncomingBundlesInput()),
      _listPeers.execute(const ListPeersInput()),
      _listResults.execute(const ListCrackedNetworksInput()),
      _listBundles.execute(const ListBundlesInput()),
    ]);
    if (isClosed) return;

    var next = state;
    AppError? error;

    switch (responses[0] as GetHandshakeHistoryOutput) {
      case GetHandshakeHistorySuccess(:final records):
        next = next.copyWith(handshakes: records);
      case GetHandshakeHistoryFailed(error: final failure):
        error ??= failure;
    }

    switch (responses[1] as LoadHashcatJobsOutput) {
      case HashcatJobsSuccess(:final jobs):
        next = next.copyWith(jobs: jobs);
      case HashcatJobsFailed(error: final failure):
        error ??= failure;
    }

    switch (responses[2] as ListIncomingBundlesOutput) {
      case ListIncomingBundlesSuccess(:final files):
        next = next.copyWith(incoming: files);
      case ListIncomingBundlesFailed(error: final failure):
        error ??= failure;
    }

    switch (responses[3] as ListPeersOutput) {
      case ListPeersSuccess(peers: final loaded):
        next = next.copyWith(peers: loaded);
      case ListPeersFailed(error: final failure):
        error ??= failure;
    }

    switch (responses[4] as ListCrackedNetworksOutput) {
      case ListCrackedNetworksSuccess(:final networks):
        next = next.copyWith(results: networks);
      case ListCrackedNetworksFailed(error: final failure):
        error ??= failure;
    }

    switch (responses[5] as ListBundlesOutput) {
      case ListBundlesSuccess(:final bundles):
        next = next.copyWith(bundles: bundles);
      case ListBundlesFailed(error: final failure):
        error ??= failure;
    }

    next = _pruneSelection(next);
    _emit(next.copyWith(loading: false, error: error));
  }

  void selectTab(SharingTab tab) {
    if (state.tab == tab) return;
    _emit(state.copyWith(tab: tab, notice: null));
  }

  void selectSource(SharingExportSource source) {
    if (state.source == source) return;
    _emit(state.copyWith(source: source, selectedExportId: null, notice: null));
  }

  void selectExportItem(String id) {
    if (state.selectedExportId == id) return;
    _emit(state.copyWith(selectedExportId: id, notice: null));
  }

  void toggleIncludeCaptures() {
    _emit(
      state.copyWith(includeCaptures: !state.includeCaptures, notice: null),
    );
  }

  /// Al apagar el cifrado se descarta la passphrase para no retenerla de más.
  void toggleEncrypt() {
    final encrypt = !state.encrypt;
    _emit(
      state.copyWith(
        encrypt: encrypt,
        passphrase: encrypt ? state.passphrase : '',
        notice: null,
      ),
    );
  }

  void setPassphrase(String value) {
    _emit(state.copyWith(passphrase: value, notice: null));
  }

  void setImportPassphrase(String value) {
    _emit(state.copyWith(importPassphrase: value, notice: null));
  }

  /// Campos del alta manual de un equipo. Se guardan como presentación y el
  /// caso de uso valida el enlace o el host/puerto/token al agregar.
  void setPairingUri(String value) {
    _emit(state.copyWith(pairingUri: value, notice: null));
  }

  void setPeerLabel(String value) {
    _emit(state.copyWith(peerLabel: value, notice: null));
  }

  void setPeerHost(String value) {
    _emit(state.copyWith(peerHost: value, notice: null));
  }

  void setPeerPort(String value) {
    _emit(state.copyWith(peerPort: value, notice: null));
  }

  void setPeerToken(String value) {
    _emit(state.copyWith(peerToken: value, notice: null));
  }

  void togglePeerTls() {
    _emit(state.copyWith(peerTls: !state.peerTls, notice: null));
  }

  void selectPeer(String? peerId) {
    if (state.selectedPeerId == peerId) return;
    _emit(
      state.copyWith(
        selectedPeerId: peerId,
        remoteBundles: const [],
        notice: null,
      ),
    );
  }

  void revealPassword(String hashKey) {
    final key = hashKey.trim();
    if (key.isEmpty || state.revealed.contains(key)) return;
    _emit(state.copyWith(revealed: {...state.revealed, key}));
  }

  /// Vuelve a enmascarar una clave ya revelada (el botón alterna).
  void hidePassword(String hashKey) {
    final key = hashKey.trim();
    if (key.isEmpty || !state.revealed.contains(key)) return;
    _emit(
      state.copyWith(
        revealed: {
          for (final revealedKey in state.revealed)
            if (revealedKey != key) revealedKey,
        },
      ),
    );
  }

  void clearError() {
    if (state.error == null) return;
    _emit(state.copyWith(error: null));
  }

  /// Abre el trabajo indicado en la pestaña de exportación.
  void focusJob(String jobId) {
    final id = jobId.trim();
    if (id.isEmpty) return;
    _emit(
      state.copyWith(
        tab: SharingTab.export,
        source: SharingExportSource.hashcat,
        selectedExportId: id,
        notice: null,
      ),
    );
  }

  /// Exporta la captura o el trabajo seleccionado.
  Future<void> exportSelected() async {
    if (state.busy) return;
    final id = switch (state.source) {
      SharingExportSource.handshake => state.selectedHandshake?.id,
      SharingExportSource.hashcat => state.selectedJob?.id,
    };
    if (id == null) {
      _emit(
        state.copyWith(
          error: null,
          notice: 'Elegí una captura o un trabajo para exportar.',
        ),
      );
      return;
    }
    final passphrase = state.passphrase;
    if (state.encrypt && passphrase.trim().isEmpty) {
      _emit(
        state.copyWith(
          error: null,
          notice: 'Escribí una contraseña para cifrar el paquete.',
        ),
      );
      return;
    }

    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Exportando paquete…',
        error: null,
        notice: null,
      ),
    );
    try {
      final output = await _exportBundle.execute(
        ExportBundleInput(
          source: state.source,
          id: id,
          includeCaptures: state.includeCaptures,
          encrypt: state.encrypt,
          passphrase: state.encrypt ? passphrase : null,
        ),
      );
      if (isClosed) return;
      switch (output) {
        case ExportBundleSuccess(:final bundle):
          _emit(
            state.copyWith(
              lastExport: bundle,
              notice: 'Paquete listo: ${bundle.bundleId}',
            ),
          );
          await _loadBundles();
        case ExportBundleFailed(:final error):
          _emit(state.copyWith(error: error));
      }
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  /// Importa el `.ddshare` de [path] y refresca el historial local.
  Future<void> importPath(String path) async {
    if (state.busy) return;
    final target = path.trim();
    if (target.isEmpty) {
      _emit(
        state.copyWith(error: null, notice: 'Elegí un paquete para importar.'),
      );
      return;
    }
    final passphrase = state.importPassphrase;

    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Importando paquete…',
        error: null,
        notice: null,
      ),
    );
    try {
      final output = await _importBundle.execute(
        ImportBundleInput(
          path: target,
          passphrase: passphrase.trim().isEmpty ? null : passphrase,
        ),
      );
      if (isClosed) return;
      switch (output) {
        case final ImportBundleSuccess success:
          _emit(
            state.copyWith(
              lastImport: success,
              notice:
                  'Paquete importado: ${success.captures} capturas, '
                  '${success.keys} claves.',
            ),
          );
          await _reloadAfterImport();
        case ImportBundleFailed(:final error):
          _emit(state.copyWith(error: error));
      }
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  Future<void> refreshIncoming() async {
    if (state.busy) return;
    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Actualizando bandeja…',
        error: null,
        notice: null,
      ),
    );
    try {
      await _loadIncoming();
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  Future<void> refreshResults() async {
    if (state.busy) return;
    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Actualizando claves…',
        error: null,
        notice: null,
      ),
    );
    try {
      await _loadResults();
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  Future<void> refreshBundles() async {
    if (state.busy) return;
    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Actualizando paquetes…',
        error: null,
        notice: null,
      ),
    );
    try {
      await _loadBundles();
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  Future<void> refreshPeers() async {
    if (state.busy) return;
    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Actualizando equipos…',
        error: null,
        notice: null,
      ),
    );
    try {
      await _loadPeers();
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  /// Refrescos internos: no toman el flag `busy` porque ya lo tiene tomado la
  /// operación que los dispara (exportar, importar, alta de equipo).
  Future<void> _loadIncoming() async {
    final output = await _listIncoming.execute(
      const ListIncomingBundlesInput(),
    );
    if (isClosed) return;
    switch (output) {
      case ListIncomingBundlesSuccess(:final files):
        _emit(state.copyWith(incoming: files));
      case ListIncomingBundlesFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  Future<void> _loadResults() async {
    final output = await _listResults.execute(const ListCrackedNetworksInput());
    if (isClosed) return;
    switch (output) {
      case ListCrackedNetworksSuccess(:final networks):
        _emit(state.copyWith(results: networks));
      case ListCrackedNetworksFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  Future<void> _loadBundles() async {
    final output = await _listBundles.execute(const ListBundlesInput());
    if (isClosed) return;
    switch (output) {
      case ListBundlesSuccess(:final bundles):
        _emit(state.copyWith(bundles: bundles));
      case ListBundlesFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  Future<void> _loadPeers() async {
    final output = await _listPeers.execute(const ListPeersInput());
    if (isClosed) return;
    switch (output) {
      case ListPeersSuccess(:final peers):
        final selected = state.selectedPeerId;
        final stillThere =
            selected != null && peers.any((peer) => peer.id == selected);
        _emit(
          state.copyWith(
            peers: peers,
            selectedPeerId: stillThere ? selected : null,
            remoteBundles: stillThere ? state.remoteBundles : const [],
          ),
        );
      case ListPeersFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  /// Valida y guarda un peer desde el enlace de pareo o los campos manuales.
  Future<void> addPeerFromForm() async {
    if (state.busy) return;
    final pairingUri = _nullIfEmpty(state.pairingUri);
    final port = int.tryParse(state.peerPort.trim());

    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Guardando equipo…',
        error: null,
        notice: null,
      ),
    );
    try {
      final output = await _addPeer.execute(
        AddPeerInput(
          pairingUri: pairingUri,
          label: _nullIfEmpty(state.peerLabel),
          host: _nullIfEmpty(state.peerHost),
          port: port,
          token: _nullIfEmpty(state.peerToken),
          tls: state.peerTls,
        ),
      );
      if (isClosed) return;
      switch (output) {
        case AddPeerSuccess(:final peer):
          await _loadPeers();
          if (isClosed) return;
          _emit(
            state.copyWith(
              selectedPeerId: peer.id,
              pairingUri: '',
              peerLabel: '',
              peerHost: '',
              peerPort: '',
              peerToken: '',
              peerTls: false,
              notice: 'Equipo agregado.',
            ),
          );
        case AddPeerFailed(:final error):
          _emit(state.copyWith(error: error));
      }
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  Future<void> removePeer(String peerId) async {
    if (state.busy) return;
    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Olvidando equipo…',
        error: null,
        notice: null,
      ),
    );
    try {
      final output = await _removePeer.execute(RemovePeerInput(peerId: peerId));
      if (isClosed) return;
      switch (output) {
        case RemovePeerSuccess(:final peerId):
          if (state.selectedPeerId == peerId) {
            _emit(
              state.copyWith(selectedPeerId: null, remoteBundles: const []),
            );
          }
          await _loadPeers();
          if (isClosed) return;
          _emit(state.copyWith(notice: 'Equipo olvidado.'));
        case RemovePeerFailed(:final error):
          _emit(state.copyWith(error: error));
      }
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  Future<void> pingPeer(String peerId) async {
    if (state.busy) return;
    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Consultando equipo…',
        error: null,
        notice: null,
      ),
    );
    try {
      final output = await _pingPeer.execute(PingPeerInput(peerId: peerId));
      if (isClosed) return;
      switch (output) {
        case PingPeerSuccess(:final info):
          final label = info.deviceLabel.trim().isEmpty
              ? info.hostname
              : info.deviceLabel.trim();
          _emit(state.copyWith(notice: 'Equipo disponible: $label'));
          await _loadPeers();
        case PingPeerFailed(:final error):
          _emit(state.copyWith(error: error));
      }
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  Future<void> loadRemote(String peerId) async {
    if (state.busy) return;
    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Leyendo paquetes del equipo…',
        error: null,
        notice: null,
      ),
    );
    try {
      final output = await _listRemoteBundles.execute(
        ListRemoteBundlesInput(peerId: peerId),
      );
      if (isClosed) return;
      switch (output) {
        case ListRemoteBundlesSuccess(:final artifacts):
          _emit(
            state.copyWith(
              selectedPeerId: peerId,
              remoteBundles: artifacts,
              notice: artifacts.isEmpty
                  ? 'El equipo no tiene paquetes disponibles.'
                  : null,
            ),
          );
        case ListRemoteBundlesFailed(:final error):
          _emit(state.copyWith(remoteBundles: const [], error: error));
      }
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  Future<void> sendBundle(String peerId, String bundleId) async {
    if (state.busy) return;
    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Enviando paquete…',
        error: null,
        notice: null,
      ),
    );
    try {
      final output = await _sendBundle.execute(
        SendBundleInput(peerId: peerId, bundleId: bundleId),
      );
      if (isClosed) return;
      switch (output) {
        case SendBundleSuccess():
          _emit(state.copyWith(notice: 'Paquete enviado.'));
          await _loadBundles();
        case SendBundleFailed(:final error):
          _emit(state.copyWith(error: error));
      }
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  /// Descarga un paquete del peer elegido y, por defecto, lo importa.
  Future<void> fetchRemote(String remoteId, {bool importAfter = true}) async {
    if (state.busy) return;
    final peerId = state.selectedPeerId;
    if (peerId == null) {
      _emit(state.copyWith(error: null, notice: 'Elegí un equipo primero.'));
      return;
    }
    final passphrase = state.importPassphrase;

    _emit(
      state.copyWith(
        busy: true,
        busyLabel: 'Descargando paquete…',
        error: null,
        notice: null,
      ),
    );
    try {
      final output = await _fetchBundle.execute(
        FetchBundleInput(
          peerId: peerId,
          remoteId: remoteId,
          importAfter: importAfter,
          passphrase: passphrase.trim().isEmpty ? null : passphrase,
        ),
      );
      if (isClosed) return;
      switch (output) {
        case FetchBundleSuccess(:final imported):
          if (imported != null) {
            _emit(
              state.copyWith(
                lastImport: imported,
                notice: 'Paquete descargado e importado.',
              ),
            );
            await _reloadAfterImport();
          } else {
            _emit(state.copyWith(notice: 'Paquete descargado.'));
            await _loadIncoming();
          }
        case FetchBundleFailed(:final error):
          _emit(state.copyWith(error: error));
      }
    } finally {
      if (!isClosed) _emit(state.copyWith(busy: false, busyLabel: null));
    }
  }

  Future<void> _refreshHandshakes() async {
    final output = await _history.load(const GetHandshakeHistoryInput());
    if (isClosed) return;
    switch (output) {
      case GetHandshakeHistorySuccess(:final records):
        final selected = state.selectedExportId;
        final stillThere =
            state.source != SharingExportSource.handshake ||
            selected == null ||
            records.any((record) => record.id == selected);
        _emit(
          state.copyWith(
            handshakes: records,
            selectedExportId: stillThere ? selected : null,
          ),
        );
      case GetHandshakeHistoryFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  Future<void> _refreshJobs() async {
    final output = await _hashcat.loadJobs(const LoadHashcatJobsInput());
    if (isClosed) return;
    switch (output) {
      case HashcatJobsSuccess(:final jobs):
        final selected = state.selectedExportId;
        final stillThere =
            state.source != SharingExportSource.hashcat ||
            selected == null ||
            jobs.any((job) => job.id == selected);
        _emit(
          state.copyWith(
            jobs: jobs,
            selectedExportId: stillThere ? selected : null,
          ),
        );
      case HashcatJobsFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  Future<void> _reloadAfterImport() async {
    await Future.wait<void>([
      _loadIncoming(),
      _refreshHandshakes(),
      _refreshJobs(),
      _loadResults(),
      _loadBundles(),
    ]);
  }

  SharingState _pruneSelection(SharingState next) {
    var pruned = next;
    final exportId = pruned.selectedExportId;
    if (exportId != null) {
      final missing = switch (pruned.source) {
        SharingExportSource.handshake => pruned.selectedHandshake == null,
        SharingExportSource.hashcat => pruned.selectedJob == null,
      };
      if (missing) pruned = pruned.copyWith(selectedExportId: null);
    }
    final peerId = pruned.selectedPeerId;
    if (peerId != null && !pruned.peers.any((peer) => peer.id == peerId)) {
      pruned = pruned.copyWith(selectedPeerId: null, remoteBundles: const []);
    }
    return pruned;
  }

  void _emit(SharingState next) {
    if (isClosed || next == state) return;
    emit(next);
  }
}

String? _nullIfEmpty(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
