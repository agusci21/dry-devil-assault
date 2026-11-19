import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_output.dart';
import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/services/peer/input_output/peer_models.dart';

/// Pestaña de primer nivel del panel de intercambio.
enum SharingTab { export, import, peers, results }

/// Centinela para distinguir "no provisto" de `null` en [SharingState.copyWith].
const Object _unset = Object();

/// Estado inmutable de `SharingCubit`.
///
/// Agrupa las cuatro vistas del intercambio (exportar, importar, pares y
/// resultados) para que el panel no reconstruya nada que no cambió. Las
/// contraseñas, passphrases y tokens solo viven en memoria y no se registran.
final class SharingState extends Equatable {
  const SharingState({
    required this.loading,
    required this.busy,
    required this.busyLabel,
    required this.error,
    required this.notice,
    required this.tab,
    required this.source,
    required this.handshakes,
    required this.jobs,
    required this.selectedExportId,
    required this.includeCaptures,
    required this.encrypt,
    required this.passphrase,
    required this.lastExport,
    required this.incoming,
    required this.importPassphrase,
    required this.lastImport,
    required this.peers,
    required this.selectedPeerId,
    required this.remoteBundles,
    required this.bundles,
    required this.pairingUri,
    required this.peerLabel,
    required this.peerHost,
    required this.peerPort,
    required this.peerToken,
    required this.peerTls,
    required this.results,
    required this.revealed,
  });

  const SharingState.initial()
    : loading = false,
      busy = false,
      busyLabel = null,
      error = null,
      notice = null,
      tab = SharingTab.export,
      source = SharingExportSource.handshake,
      handshakes = const [],
      jobs = const [],
      selectedExportId = null,
      includeCaptures = false,
      encrypt = true,
      passphrase = '',
      lastExport = null,
      incoming = const [],
      importPassphrase = '',
      lastImport = null,
      peers = const [],
      selectedPeerId = null,
      remoteBundles = const [],
      bundles = const [],
      pairingUri = '',
      peerLabel = '',
      peerHost = '',
      peerPort = '',
      peerToken = '',
      peerTls = false,
      results = const [],
      revealed = const {};

  final bool loading;
  final bool busy;
  final String? busyLabel;
  final AppError? error;
  final String? notice;

  final SharingTab tab;

  /// Origen de la lista de exportación: capturas propias o trabajos de hashcat.
  final SharingExportSource source;
  final List<HandshakeRecord> handshakes;
  final List<HashcatJob> jobs;

  /// `HandshakeRecord.id` o `HashcatJob.id` según [source].
  final String? selectedExportId;
  final bool includeCaptures;

  /// Cifra el paquete con [passphrase]. Por defecto un `.ddshare` va cifrado.
  final bool encrypt;
  final String passphrase;
  final SharingBundle? lastExport;

  final List<IncomingBundleFile> incoming;
  final String importPassphrase;
  final ImportBundleSuccess? lastImport;

  final List<SharingPeer> peers;
  final String? selectedPeerId;
  final List<RemoteArtifact> remoteBundles;
  final List<SharingBundle> bundles;

  /// Formulario de alta manual o por enlace de pareo.
  final String pairingUri;
  final String peerLabel;
  final String peerHost;

  /// Se mantiene como texto porque lo edita un `DdTextField`; el cubit lo
  /// convierte a entero al invocar `AddPeer`.
  final String peerPort;
  final String peerToken;
  final bool peerTls;

  final List<CrackedNetwork> results;

  /// `hashKey` de las contraseñas que el operador pidió ver en claro.
  final Set<String> revealed;

  HandshakeRecord? get selectedHandshake {
    final id = selectedExportId;
    if (source != SharingExportSource.handshake || id == null) return null;
    for (final record in handshakes) {
      if (record.id == id) return record;
    }
    return null;
  }

  HashcatJob? get selectedJob {
    final id = selectedExportId;
    if (source != SharingExportSource.hashcat || id == null) return null;
    for (final job in jobs) {
      if (job.id == id) return job;
    }
    return null;
  }

  SharingPeer? get selectedPeer {
    final id = selectedPeerId;
    if (id == null) return null;
    for (final peer in peers) {
      if (peer.id == id) return peer;
    }
    return null;
  }

  /// Hay un elemento válido seleccionado para exportar.
  bool get canExport => switch (source) {
    SharingExportSource.handshake => selectedHandshake != null,
    SharingExportSource.hashcat => selectedJob != null,
  };

  SharingState copyWith({
    bool? loading,
    bool? busy,
    Object? busyLabel = _unset,
    Object? error = _unset,
    Object? notice = _unset,
    SharingTab? tab,
    SharingExportSource? source,
    List<HandshakeRecord>? handshakes,
    List<HashcatJob>? jobs,
    Object? selectedExportId = _unset,
    bool? includeCaptures,
    bool? encrypt,
    String? passphrase,
    Object? lastExport = _unset,
    List<IncomingBundleFile>? incoming,
    String? importPassphrase,
    Object? lastImport = _unset,
    List<SharingPeer>? peers,
    Object? selectedPeerId = _unset,
    List<RemoteArtifact>? remoteBundles,
    List<SharingBundle>? bundles,
    String? pairingUri,
    String? peerLabel,
    String? peerHost,
    String? peerPort,
    String? peerToken,
    bool? peerTls,
    List<CrackedNetwork>? results,
    Set<String>? revealed,
  }) {
    return SharingState(
      loading: loading ?? this.loading,
      busy: busy ?? this.busy,
      busyLabel: identical(busyLabel, _unset)
          ? this.busyLabel
          : busyLabel as String?,
      error: identical(error, _unset) ? this.error : error as AppError?,
      notice: identical(notice, _unset) ? this.notice : notice as String?,
      tab: tab ?? this.tab,
      source: source ?? this.source,
      handshakes: handshakes ?? this.handshakes,
      jobs: jobs ?? this.jobs,
      selectedExportId: identical(selectedExportId, _unset)
          ? this.selectedExportId
          : selectedExportId as String?,
      includeCaptures: includeCaptures ?? this.includeCaptures,
      encrypt: encrypt ?? this.encrypt,
      passphrase: passphrase ?? this.passphrase,
      lastExport: identical(lastExport, _unset)
          ? this.lastExport
          : lastExport as SharingBundle?,
      incoming: incoming ?? this.incoming,
      importPassphrase: importPassphrase ?? this.importPassphrase,
      lastImport: identical(lastImport, _unset)
          ? this.lastImport
          : lastImport as ImportBundleSuccess?,
      peers: peers ?? this.peers,
      selectedPeerId: identical(selectedPeerId, _unset)
          ? this.selectedPeerId
          : selectedPeerId as String?,
      remoteBundles: remoteBundles ?? this.remoteBundles,
      bundles: bundles ?? this.bundles,
      pairingUri: pairingUri ?? this.pairingUri,
      peerLabel: peerLabel ?? this.peerLabel,
      peerHost: peerHost ?? this.peerHost,
      peerPort: peerPort ?? this.peerPort,
      peerToken: peerToken ?? this.peerToken,
      peerTls: peerTls ?? this.peerTls,
      results: results ?? this.results,
      revealed: revealed ?? this.revealed,
    );
  }

  @override
  List<Object?> get props => [
    loading,
    busy,
    busyLabel,
    error,
    notice,
    tab,
    source,
    handshakes,
    jobs,
    selectedExportId,
    includeCaptures,
    encrypt,
    passphrase,
    lastExport,
    incoming,
    importPassphrase,
    lastImport,
    peers,
    selectedPeerId,
    remoteBundles,
    bundles,
    pairingUri,
    peerLabel,
    peerHost,
    peerPort,
    peerToken,
    peerTls,
    results,
    revealed,
  ];

  /// Oculta passphrases y token: `Equatable` expondría los `props` en el log.
  @override
  String toString() =>
      'SharingState(tab: $tab, source: $source, loading: $loading, '
      'busy: $busy, busyLabel: $busyLabel, error: $error, notice: $notice, '
      'handshakes: ${handshakes.length}, jobs: ${jobs.length}, '
      'selectedExportId: $selectedExportId, peers: ${peers.length}, '
      'selectedPeerId: $selectedPeerId, results: ${results.length}, '
      'passphrase: ***, importPassphrase: ***, peerToken: ***)';
}
