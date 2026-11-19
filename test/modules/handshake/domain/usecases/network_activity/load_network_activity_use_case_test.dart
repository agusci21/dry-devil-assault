import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/input/load_network_activity_input.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/load_network_activity_use_case.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/output/load_network_activity_output.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';

import '../../../../hashcat/hashcat_test_helpers.dart'
    show FakeHashcatRepository, buildJob;
import '../../../handshake_test_helpers.dart'
    show FakeHandshakeHistoryRepository;

void main() {
  final now = DateTime.utc(2026, 1, 1, 10);

  group('LoadNetworkActivityUseCase', () {
    test('atribuye captura, fallo y crackeo a la misma red', () async {
      final capturedAt = now.subtract(const Duration(hours: 3));
      final failedAt = now.subtract(const Duration(hours: 1));
      final crackedAt = now.subtract(const Duration(minutes: 30));
      final history = FakeHandshakeHistoryRepository()
        ..loadResult = Success<List<HandshakeRecord>>([
          _record(id: 'a', finishedAt: capturedAt),
          _record(
            id: 'b',
            finishedAt: failedAt,
            hashCount: 0,
            hashPath: null,
            outcome: HandshakeOutcome.cancelled,
          ),
        ]);
      final hashcat = FakeHashcatRepository()
        ..jobsResult = Success<List<HashcatJob>>([
          buildJob(
            hashPath: '/hashes/a.hc22000',
            findings: const [HashcatFinding(hash: 'h', password: 'p')],
          ).copyWith(
            startedAt: now.subtract(const Duration(hours: 4)),
            finishedAt: crackedAt,
          ),
        ]);

      final output = await LoadNetworkActivityUseCase(
        history: history,
        hashcatRepository: hashcat,
      ).execute(const LoadNetworkActivityInput());

      final index = (output as LoadNetworkActivitySuccess).index;
      final activity = index.find(bssid: 'AA-BB-CC-DD-EE-FF');

      expect(activity, isNotNull);
      final found = activity!;
      expect(found.bssid, 'aa:bb:cc:dd:ee:ff');
      expect(found.ssid, 'MiRed');
      expect(found.lastCaptureAt, capturedAt);
      expect(found.lastFailedAt, failedAt);
      expect(found.lastCrackedAt, capturedAt);
      expect(index.find(ssid: ' mired '), found);
      expect(hashcat.loadInsightsCalls, 1);
      expect(history.loadCalls, 1);
    });

    test('atribuye una captura global a cada red de networks[]', () async {
      final at = now.subtract(const Duration(hours: 2));
      final crackedAt = now.subtract(const Duration(minutes: 45));
      final history = FakeHandshakeHistoryRepository()
        ..loadResult = Success<List<HandshakeRecord>>([
          _record(
            id: 'multi',
            finishedAt: at,
            bssid: null,
            ssid: null,
            hashPath: '/hashes/multi.hc22000',
            networks: const [
              HandshakeNetwork(
                bssid: 'AA:BB:CC:DD:EE:01',
                ssid: 'RedUno',
                eapolCount: 1,
                pmkidCount: 0,
              ),
              HandshakeNetwork(
                bssid: 'AA:BB:CC:DD:EE:02',
                ssid: 'RedDos',
                eapolCount: 1,
                pmkidCount: 0,
              ),
            ],
          ),
        ]);
      final hashcat = FakeHashcatRepository()
        ..jobsResult = Success<List<HashcatJob>>([
          buildJob(hashPath: '/hashes/multi.hc22000')
              .copyWith(recoveredHashes: 1, finishedAt: crackedAt),
        ]);

      final output = await LoadNetworkActivityUseCase(
        history: history,
        hashcatRepository: hashcat,
      ).execute(const LoadNetworkActivityInput());

      final index = (output as LoadNetworkActivitySuccess).index;
      for (final bssid in ['aa:bb:cc:dd:ee:01', 'aa:bb:cc:dd:ee:02']) {
        final activity = index.find(bssid: bssid);
        expect(activity?.lastCaptureAt, at, reason: bssid);
        expect(activity?.lastCrackedAt, at, reason: bssid);
        expect(activity?.lastFailedAt, isNull, reason: bssid);
      }
      expect(index.bySsid.keys, containsAll(['reduno', 'reddos']));
    });

    test('propaga el AppError del historial', () async {
      final history = FakeHandshakeHistoryRepository()
        ..loadResult = const Failure<List<HandshakeRecord>>(GenericError());

      final output = await LoadNetworkActivityUseCase(
        history: history,
        hashcatRepository: FakeHashcatRepository(),
      ).execute(const LoadNetworkActivityInput());

      expect(output, isA<LoadNetworkActivityFailed>());
    });
  });
}

HandshakeRecord _record({
  required String id,
  required DateTime finishedAt,
  String? bssid = 'AA:BB:CC:DD:EE:FF',
  String? ssid = 'MiRed',
  int hashCount = 2,
  String? hashPath = '/hashes/a.hc22000',
  HandshakeOutcome outcome = HandshakeOutcome.completed,
  List<HandshakeNetwork> networks = const [],
}) {
  return HandshakeRecord(
    id: id,
    interfaceName: 'wlan1',
    outcome: outcome,
    passive: false,
    startedAt: finishedAt.subtract(const Duration(minutes: 5)),
    finishedAt: finishedAt,
    duration: const Duration(minutes: 5),
    targetBssid: bssid,
    targetSsid: ssid,
    hashPath: hashPath,
    hashCount: hashCount,
    capturePath: hashCount > 0 ? null : '/captures/$id.pcapng',
    networks: networks,
  );
}
