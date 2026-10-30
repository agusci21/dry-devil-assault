import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_hash_catalog.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_hash_source.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

final DateTime t0 = DateTime.utc(2026, 1, 1, 10);

const HandshakeNetwork networkA = HandshakeNetwork(
  bssid: 'AA:BB:CC:DD:EE:FF',
  ssid: 'Casa',
  eapolCount: 2,
  pmkidCount: 0,
);

const HandshakeNetwork networkB = HandshakeNetwork(
  bssid: '11:22:33:44:55:66',
  ssid: 'Vecina',
  eapolCount: 1,
  pmkidCount: 1,
);

HashcatHashSource buildSource({
  String id = 'launch',
  String? hashPath = '/hashes/a.hc22000',
  String? ssid = 'Casa',
  int hashCount = 2,
  List<HandshakeNetwork> networks = const [],
  String? bssid,
  DateTime? captureAt,
  int? channel,
}) {
  return HashcatHashSource(
    id: id,
    label: ssid ?? 'Captura',
    subtitle: '',
    hashPath: hashPath,
    hashCount: hashCount,
    ssid: ssid,
    networks: networks,
    bssid: bssid,
    captureAt: captureAt,
    channel: channel,
  );
}

HashcatJob buildTestJob({
  String id = 'job-1',
  String hashPath = '/hashes/a.hc22000',
  String targetLabel = 'Casa',
  String? ssid = 'Casa',
  HashcatJobStatus status = HashcatJobStatus.completed,
  DateTime? createdAt,
  DateTime? startedAt,
  DateTime? finishedAt,
  String wordlistPath = '/words/rockyou.txt',
  HashcatWordlistSource wordlistSource = HashcatWordlistSource.system,
  List<String> ruleIds = const ['basic'],
  String profileId = 'balanced',
  String deviceName = 'Cortex-A53',
  int recoveredHashes = 0,
  int totalHashes = 1,
  List<HashcatFinding> findings = const [],
}) {
  final created = createdAt ?? t0;
  return HashcatJob(
    id: id,
    createdAt: created,
    updatedAt: created,
    targetLabel: targetLabel,
    ssid: ssid,
    hashPath: hashPath,
    hashMode: 22000,
    profileId: profileId,
    wordlistPath: wordlistPath,
    wordlistSource: wordlistSource,
    ruleIds: ruleIds,
    deviceId: 1,
    deviceName: deviceName,
    deviceType: HashcatDeviceType.cpu,
    autoPauseEnabled: false,
    tempThresholdC: 80,
    status: status,
    sessionName: id,
    restoreFilePath: '/jobs/$id/restore',
    potfilePath: '/jobs/$id/hashcat.potfile',
    outfilePath: '/jobs/$id/found.txt',
    startedAt: startedAt,
    finishedAt: finishedAt,
    recoveredHashes: recoveredHashes,
    totalHashes: totalHashes,
    findings: findings,
  );
}

void main() {
  group('HashcatCaptureStatus', () {
    test('expone las etiquetas en español', () {
      expect(
        [for (final status in HashcatCaptureStatus.values) status.label],
        ['Crackeado', 'En curso', 'Pausado', 'Sin éxito', 'Sin probar'],
      );
    });
  });

  group('HashcatAttemptOutcome', () {
    test('expone las etiquetas en español', () {
      expect(
        [for (final outcome in HashcatAttemptOutcome.values) outcome.label],
        [
          'Crackeado',
          'Agotado',
          'Detenido',
          'Falló',
          'Pausado',
          'En curso',
          'En cola',
        ],
      );
    });
  });

  group('catálogo vacío', () {
    test('sin fuentes ni jobs está vacío y con totales a cero', () {
      final catalog = HashcatHashCatalog.build(
        sources: const [],
        jobs: const [],
      );

      expect(catalog.isEmpty, isTrue);
      expect(catalog.captures, isEmpty);
      expect(catalog.totalHashes, 0);
      expect(catalog.crackedCaptures, 0);
      expect(catalog.pendingCaptures, 0);
      expect(catalog.totalAttempts, 0);
      expect(catalog.recoveredHashes, 0);
      final empty = HashcatHashCatalog.empty();
      expect(empty.isEmpty, isTrue);
      expect(empty.recoveredHashes, 0);
      expect(catalog, empty);
      expect(catalog.props, [const <HashcatCapturedHash>[], 0, 0, 0, 0, 0]);
    });
  });

  group('solo fuentes', () {
    test('crea una captura sin probar con los datos de la fuente', () {
      final source = buildSource(
        hashCount: 2,
        ssid: 'Casa',
        networks: const [networkA, networkB],
        bssid: 'FF:EE:DD:CC:BB:AA',
        captureAt: t0,
        channel: 6,
      );
      final catalog = HashcatHashCatalog.build(
        sources: [source],
        jobs: const [],
      );

      final capture = catalog.captures.single;
      expect(capture.hashPath, '/hashes/a.hc22000');
      expect(capture.ssid, 'Casa');
      expect(capture.bssid, 'AA:BB:CC:DD:EE:FF');
      expect(capture.captureAt, t0);
      expect(capture.hashCount, 2);
      expect(capture.networks, const [networkA, networkB]);
      expect(capture.channel, 6);
      expect(capture.attempts, isEmpty);
      expect(capture.findings, isEmpty);
      expect(capture.status, HashcatCaptureStatus.untried);
      expect(capture.isCracked, isFalse);
      expect(capture.isInProgress, isFalse);
      expect(capture.lastAttempt, isNull);
      expect(capture.recoveredCount, 0);
      expect(catalog.totalHashes, 2);
      expect(catalog.pendingCaptures, 1);
      expect(catalog.crackedCaptures, 0);
      expect(catalog.totalAttempts, 0);
      expect(catalog.recoveredHashes, 0);
    });

    test('omitir las fuentes sin hashPath usable', () {
      final catalog = HashcatHashCatalog.build(
        sources: [
          buildSource(hashPath: null),
          buildSource(id: 'blank', hashPath: '   '),
        ],
        jobs: const [],
      );

      expect(catalog.isEmpty, isTrue);
    });

    test('usa el BSSID del registro cuando no hay redes', () {
      final capture = HashcatHashCatalog.build(
        sources: [buildSource(bssid: ' AA:BB:CC:DD:EE:FF ')],
        jobs: const [],
      ).captures.single;

      expect(capture.networks, isEmpty);
      expect(capture.bssid, 'AA:BB:CC:DD:EE:FF');
      expect(capture.ssid, 'Casa');
      expect(capture.captureAt, isNull);
    });
  });

  group('solo jobs', () {
    test('deriva la captura del job huérfano con fallback', () {
      final job = buildTestJob(
        ssid: 'Vecina',
        finishedAt: t0.add(const Duration(hours: 2)),
        totalHashes: 3,
        findings: [const HashcatFinding(hash: 'h1', password: 'pass')],
      );
      final catalog = HashcatHashCatalog.build(sources: const [], jobs: [job]);

      final capture = catalog.captures.single;
      expect(capture.hashPath, '/hashes/a.hc22000');
      expect(capture.ssid, 'Vecina');
      expect(capture.bssid, isNull);
      expect(capture.captureAt, t0.add(const Duration(hours: 2)));
      expect(capture.hashCount, 3);
      expect(capture.networks, isEmpty);
      expect(capture.channel, isNull);
      expect(capture.status, HashcatCaptureStatus.cracked);
      expect(capture.attempts.single.jobId, 'job-1');
      expect(catalog.totalHashes, 3);
    });

    test('cae al targetLabel y luego a null', () {
      final fromLabel = HashcatHashCatalog.build(
        sources: const [],
        jobs: [buildTestJob(ssid: null, targetLabel: '  Red abierta  ')],
      ).captures.single;
      expect(fromLabel.ssid, 'Red abierta');

      final withoutSsid = HashcatHashCatalog.build(
        sources: const [],
        jobs: [buildTestJob(ssid: '  ', targetLabel: '   ')],
      ).captures.single;
      expect(withoutSsid.ssid, isNull);

      final trimmedSsid = HashcatHashCatalog.build(
        sources: const [],
        jobs: [buildTestJob(ssid: '  Casa  ')],
      ).captures.single;
      expect(trimmedSsid.ssid, 'Casa');
    });

    test('ignora jobs con hashPath vacío', () {
      final catalog = HashcatHashCatalog.build(
        sources: const [],
        jobs: [buildTestJob(hashPath: '   ')],
      );

      expect(catalog.isEmpty, isTrue);
    });

    test('prefiere la fecha del job más reciente para el fallback', () {
      final older = buildTestJob(
        id: 'old',
        ssid: null,
        targetLabel: 'Antigua',
        createdAt: t0,
        totalHashes: 1,
      );
      final newer = buildTestJob(
        id: 'new',
        ssid: null,
        targetLabel: 'Nueva',
        createdAt: t0.add(const Duration(hours: 1)),
        totalHashes: 4,
      );
      final capture = HashcatHashCatalog.build(
        sources: const [],
        jobs: [newer, older],
      ).captures.single;

      expect(capture.ssid, 'Nueva');
      expect(capture.hashCount, 4);
      expect(capture.attempts.first.jobId, 'new');
    });
  });

  group('intentos', () {
    test('varios intentos: el crackeado nuevo gana y deduplica findings', () {
      final old = buildTestJob(
        id: 'old',
        status: HashcatJobStatus.failed,
        createdAt: t0,
        finishedAt: t0.add(const Duration(hours: 1)),
        findings: const [HashcatFinding(hash: 'h1', password: 'old')],
      );
      final recent = buildTestJob(
        id: 'new',
        status: HashcatJobStatus.completed,
        createdAt: t0,
        finishedAt: t0.add(const Duration(hours: 2)),
        findings: const [HashcatFinding(hash: 'h1', password: 'new')],
      );
      final source = buildSource(captureAt: t0);
      final capture = HashcatHashCatalog.build(
        sources: [source],
        jobs: [old, recent],
      ).captures.single;

      expect(capture.status, HashcatCaptureStatus.cracked);
      expect(capture.isCracked, isTrue);
      expect(capture.attempts.map((attempt) => attempt.jobId), ['new', 'old']);
      expect(capture.attempts.first.outcome, HashcatAttemptOutcome.cracked);
      expect(capture.attempts.last.outcome, HashcatAttemptOutcome.failed);
      expect(capture.attempts.last.isSuccessful, isTrue);
      expect(capture.lastAttempt?.jobId, 'new');
      expect(capture.findings, const [
        HashcatFinding(hash: 'h1', password: 'new'),
      ]);
      expect(capture.recoveredCount, 1);
    });

    test('findings de intentos distintos se unen', () {
      final first = buildTestJob(
        id: 'first',
        finishedAt: t0.add(const Duration(hours: 1)),
        findings: const [HashcatFinding(hash: 'h1', password: 'a')],
      );
      final second = buildTestJob(
        id: 'second',
        finishedAt: t0.add(const Duration(hours: 2)),
        findings: const [HashcatFinding(hash: 'h2', password: 'b')],
      );
      final capture = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [first, second],
      ).captures.single;

      expect(capture.findings, const [
        HashcatFinding(hash: 'h2', password: 'b'),
        HashcatFinding(hash: 'h1', password: 'a'),
      ]);
      expect(capture.recoveredCount, 2);
    });

    test('usa finishedAt, luego startedAt y luego createdAt', () {
      final finished = buildTestJob(
        id: 'finished',
        createdAt: t0,
        startedAt: t0.add(const Duration(minutes: 1)),
        finishedAt: t0.add(const Duration(minutes: 2)),
      );
      final started = buildTestJob(
        id: 'started',
        createdAt: t0,
        startedAt: t0.add(const Duration(minutes: 3)),
      );
      final created = buildTestJob(
        id: 'created',
        createdAt: t0.add(const Duration(minutes: 4)),
      );
      final capture = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [finished, started, created],
      ).captures.single;

      expect(capture.attempts.map((attempt) => attempt.jobId), [
        'created',
        'started',
        'finished',
      ]);
      expect(capture.attempts.first.date, t0.add(const Duration(minutes: 4)));
      expect(capture.captureAt, t0.add(const Duration(minutes: 2)));
    });

    test('mapea todos los estados a outcomes', () {
      const cases = [
        (
          HashcatJobStatus.running,
          HashcatAttemptOutcome.running,
          HashcatCaptureStatus.inProgress,
        ),
        (
          HashcatJobStatus.queued,
          HashcatAttemptOutcome.queued,
          HashcatCaptureStatus.inProgress,
        ),
        (
          HashcatJobStatus.paused,
          HashcatAttemptOutcome.paused,
          HashcatCaptureStatus.paused,
        ),
        (
          HashcatJobStatus.pausedThermal,
          HashcatAttemptOutcome.paused,
          HashcatCaptureStatus.paused,
        ),
        (
          HashcatJobStatus.stopped,
          HashcatAttemptOutcome.stopped,
          HashcatCaptureStatus.unsuccessful,
        ),
        (
          HashcatJobStatus.failed,
          HashcatAttemptOutcome.failed,
          HashcatCaptureStatus.unsuccessful,
        ),
        (
          HashcatJobStatus.exhausted,
          HashcatAttemptOutcome.exhausted,
          HashcatCaptureStatus.unsuccessful,
        ),
        (
          HashcatJobStatus.completed,
          HashcatAttemptOutcome.exhausted,
          HashcatCaptureStatus.unsuccessful,
        ),
      ];

      for (final (status, outcome, captureStatus) in cases) {
        final capture = HashcatHashCatalog.build(
          sources: [buildSource()],
          jobs: [buildTestJob(status: status)],
        ).captures.single;

        expect(capture.attempts.single.outcome, outcome, reason: '$status');
        expect(capture.status, captureStatus, reason: '$status');
        expect(capture.attempts.single.isSuccessful, isFalse);
      }
    });

    test('recoveredHashes > 0 sin findings es crackeado', () {
      final job = buildTestJob(
        status: HashcatJobStatus.completed,
        recoveredHashes: 3,
      );
      final capture = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [job],
      ).captures.single;

      expect(capture.status, HashcatCaptureStatus.cracked);
      expect(capture.findings, isEmpty);
      expect(capture.recoveredCount, 3);
      expect(capture.isCracked, isTrue);
      expect(capture.isInProgress, isFalse);
      expect(capture.attempts.single.isSuccessful, isTrue);
      expect(capture.attempts.single.recoveredHashes, 3);
    });

    test('cracked gana sobre un intento en curso', () {
      final running = buildTestJob(
        id: 'running',
        status: HashcatJobStatus.running,
        finishedAt: t0.add(const Duration(hours: 2)),
      );
      final cracked = buildTestJob(
        id: 'cracked',
        status: HashcatJobStatus.completed,
        finishedAt: t0.add(const Duration(hours: 1)),
        recoveredHashes: 1,
      );
      final capture = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [running, cracked],
      ).captures.single;

      expect(capture.status, HashcatCaptureStatus.cracked);
      expect(capture.isInProgress, isFalse);
      expect(capture.attempts.first.jobId, 'running');
    });

    test('un intento en curso gana sobre uno pausado', () {
      final paused = buildTestJob(
        id: 'paused',
        status: HashcatJobStatus.paused,
        finishedAt: t0.add(const Duration(hours: 2)),
      );
      final queued = buildTestJob(
        id: 'queued',
        status: HashcatJobStatus.queued,
        finishedAt: t0.add(const Duration(hours: 1)),
      );
      final capture = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [paused, queued],
      ).captures.single;

      expect(capture.status, HashcatCaptureStatus.inProgress);
      expect(capture.isInProgress, isTrue);
    });
  });

  group('etiquetas del intento', () {
    test('diccionario del sistema y personalizado usan el basename', () {
      expect(
        HashcatHashCatalog.build(
          sources: [buildSource()],
          jobs: [buildTestJob(wordlistPath: '/words/rockyou.txt')],
        ).captures.single.attempts.single.wordlistLabel,
        'rockyou.txt',
      );
      expect(
        HashcatHashCatalog.build(
          sources: [buildSource()],
          jobs: [
            buildTestJob(
              wordlistPath: r'C:\dicts\words.txt',
              wordlistSource: HashcatWordlistSource.custom,
            ),
          ],
        ).captures.single.attempts.single.wordlistLabel,
        'words.txt',
      );
    });

    test(
      'usan un respaldo cuando la ruta está vacía o termina en separador',
      () {
        for (final path in ['', '   ', '/words/', r'C:\dicts\']) {
          final system = HashcatHashCatalog.build(
            sources: [buildSource()],
            jobs: [buildTestJob(wordlistPath: path)],
          ).captures.single.attempts.single;
          expect(system.wordlistLabel, 'Diccionario', reason: path);
          expect(system.wordlistSource, HashcatWordlistSource.system);
        }

        for (final path in ['', r'C:\']) {
          final bundled = HashcatHashCatalog.build(
            sources: [buildSource()],
            jobs: [
              buildTestJob(
                wordlistPath: path,
                wordlistSource: HashcatWordlistSource.bundled,
              ),
            ],
          ).captures.single.attempts.single;
          expect(bundled.wordlistLabel, 'Incluido', reason: path);
        }
      },
    );

    test('bundled usa "Incluido: <basename>"', () {
      final attempt = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [
          buildTestJob(
            wordlistPath: '/assets/hashcat/wordlists/top1000.txt',
            wordlistSource: HashcatWordlistSource.bundled,
          ),
        ],
      ).captures.single.attempts.single;

      expect(attempt.wordlistLabel, 'Incluido: top1000.txt');
      expect(attempt.wordlistSource, HashcatWordlistSource.bundled);
    });

    test('ssid usa "Diccionario SSID"', () {
      final attempt = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [
          buildTestJob(
            wordlistPath: '/jobs/job-1/ssid_candidates.txt',
            wordlistSource: HashcatWordlistSource.ssid,
          ),
        ],
      ).captures.single.attempts.single;

      expect(attempt.wordlistLabel, 'Diccionario SSID');
    });

    test('resuelve reglas en orden y tolera ids desconocidos', () {
      final attempt = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [
          buildTestJob(
            ruleIds: const ['years', 'desconocida', 'basic'],
            profileId: 'maximum',
            deviceName: 'GeForce GTX 1050',
          ),
        ],
      ).captures.single.attempts.single;

      expect(attempt.ruleLabels, ['Años', 'desconocida', 'Básicas']);
      expect(attempt.profileLabel, 'Máximo');
      expect(attempt.deviceName, 'GeForce GTX 1050');
      expect(attempt.wordlistLabel, 'rockyou.txt');
    });

    test('un perfil desconocido cae en Equilibrado', () {
      final attempt = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [buildTestJob(profileId: 'inexistente')],
      ).captures.single.attempts.single;

      expect(attempt.profileLabel, 'Equilibrado');
    });
  });

  group('orden y totales', () {
    test('ordena por captureAt descendente y deja los nulos al final', () {
      final newer = buildSource(
        id: 'newer',
        hashPath: '/hashes/newer.hc22000',
        ssid: 'Zeta',
        captureAt: t0.add(const Duration(hours: 2)),
      );
      final older = buildSource(
        id: 'older',
        hashPath: '/hashes/older.hc22000',
        ssid: 'Alfa',
        captureAt: t0.add(const Duration(hours: 1)),
      );
      final unknown = buildSource(
        id: 'unknown',
        hashPath: '/hashes/unknown.hc22000',
        ssid: 'Beta',
        captureAt: null,
      );
      final catalog = HashcatHashCatalog.build(
        sources: [unknown, older, newer],
        jobs: const [],
      );

      expect(catalog.captures.map((capture) => capture.ssid), [
        'Zeta',
        'Alfa',
        'Beta',
      ]);
    });

    test('desempata por SSID y luego por hashPath', () {
      final bySsid = HashcatHashCatalog.build(
        sources: [
          buildSource(
            hashPath: '/hashes/z.hc22000',
            ssid: 'Zeta',
            captureAt: t0,
          ),
          buildSource(
            hashPath: '/hashes/a.hc22000',
            ssid: 'Alfa',
            captureAt: t0,
          ),
        ],
        jobs: const [],
      );
      expect(bySsid.captures.map((capture) => capture.ssid), ['Alfa', 'Zeta']);

      final byPath = HashcatHashCatalog.build(
        sources: [
          buildSource(
            hashPath: '/hashes/b.hc22000',
            ssid: 'Alfa',
            captureAt: t0,
          ),
          buildSource(
            hashPath: '/hashes/a.hc22000',
            ssid: 'Alfa',
            captureAt: t0,
          ),
        ],
        jobs: const [],
      );
      expect(byPath.captures.map((capture) => capture.hashPath), [
        '/hashes/a.hc22000',
        '/hashes/b.hc22000',
      ]);
    });

    test('deja al final una captura sin fecha frente a una con fecha', () {
      final catalog = HashcatHashCatalog.build(
        sources: [
          buildSource(
            hashPath: '/hashes/unknown.hc22000',
            ssid: 'Sin fecha',
            captureAt: null,
          ),
          buildSource(
            hashPath: '/hashes/known.hc22000',
            ssid: 'Con fecha',
            captureAt: t0,
          ),
        ],
        jobs: const [],
      );

      expect(catalog.captures.map((capture) => capture.ssid), [
        'Con fecha',
        'Sin fecha',
      ]);
      expect(catalog.captures.last.captureAt, isNull);
    });

    test('desempata sin SSID cuando hay capturas sin fecha', () {
      final catalog = HashcatHashCatalog.build(
        sources: [
          buildSource(hashPath: '/hashes/b.hc22000', ssid: null),
          buildSource(hashPath: '/hashes/a.hc22000', ssid: null),
        ],
        jobs: const [],
      );

      expect(catalog.captures.map((capture) => capture.hashPath), [
        '/hashes/a.hc22000',
        '/hashes/b.hc22000',
      ]);
    });

    test('suma hashes, intentos y hashes recuperados', () {
      final cracked = buildSource(
        hashPath: '/hashes/a.hc22000',
        ssid: 'Alfa',
        hashCount: 2,
        captureAt: t0.add(const Duration(hours: 2)),
      );
      final failed = buildSource(
        hashPath: '/hashes/b.hc22000',
        ssid: 'Beta',
        hashCount: 3,
        captureAt: t0.add(const Duration(hours: 1)),
      );
      final untried = buildSource(
        hashPath: '/hashes/c.hc22000',
        ssid: 'Gamma',
        hashCount: 4,
        captureAt: null,
      );
      final catalog = HashcatHashCatalog.build(
        sources: [cracked, failed, untried],
        jobs: [
          buildTestJob(
            id: 'cracked',
            hashPath: '/hashes/a.hc22000',
            finishedAt: t0,
            recoveredHashes: 1,
            findings: const [HashcatFinding(hash: 'h1', password: 'x')],
          ),
          buildTestJob(
            id: 'failed',
            hashPath: '/hashes/b.hc22000',
            finishedAt: t0,
            status: HashcatJobStatus.failed,
          ),
        ],
      );

      expect(catalog.captures.first.isCracked, isTrue);
      expect(catalog.captures.last.status, HashcatCaptureStatus.untried);
      expect(catalog.totalHashes, 9);
      expect(catalog.crackedCaptures, 1);
      expect(catalog.pendingCaptures, 2);
      expect(catalog.totalAttempts, 2);
      expect(catalog.recoveredHashes, 1);
      expect(catalog.isEmpty, isFalse);
    });
  });

  group('Equatable', () {
    test('el intento compara todos sus campos', () {
      final findings = [const HashcatFinding(hash: 'h', password: 'p')];
      final attempt = HashcatHashAttempt(
        jobId: 'job',
        date: t0,
        wordlistLabel: 'rockyou.txt',
        wordlistSource: HashcatWordlistSource.system,
        ruleLabels: const ['Básicas'],
        profileLabel: 'Equilibrado',
        outcome: HashcatAttemptOutcome.cracked,
        recoveredHashes: 1,
        findings: findings,
        deviceName: 'CPU',
      );
      final same = HashcatHashAttempt(
        jobId: 'job',
        date: t0,
        wordlistLabel: 'rockyou.txt',
        wordlistSource: HashcatWordlistSource.system,
        ruleLabels: const ['Básicas'],
        profileLabel: 'Equilibrado',
        outcome: HashcatAttemptOutcome.cracked,
        recoveredHashes: 1,
        findings: findings,
        deviceName: 'CPU',
      );

      expect(attempt, same);
      expect(attempt.hashCode, same.hashCode);
      expect(attempt.props, [
        'job',
        t0,
        'rockyou.txt',
        HashcatWordlistSource.system,
        const ['Básicas'],
        'Equilibrado',
        HashcatAttemptOutcome.cracked,
        1,
        findings,
        'CPU',
      ]);
      expect(
        attempt,
        isNot(
          HashcatHashAttempt(
            jobId: 'other',
            date: t0,
            wordlistLabel: 'rockyou.txt',
            wordlistSource: HashcatWordlistSource.system,
            ruleLabels: const ['Básicas'],
            profileLabel: 'Equilibrado',
            outcome: HashcatAttemptOutcome.cracked,
            recoveredHashes: 1,
            findings: findings,
            deviceName: 'CPU',
          ),
        ),
      );
    });

    test('la captura compara todos sus campos', () {
      final catalog = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [buildTestJob()],
      );
      final capture = catalog.captures.single;
      final other = HashcatHashCatalog.build(
        sources: [buildSource()],
        jobs: [buildTestJob()],
      ).captures.single;

      expect(capture, other);
      expect(capture.hashCode, other.hashCode);
      expect(capture.props, [
        '/hashes/a.hc22000',
        'Casa',
        null,
        t0,
        2,
        const <HandshakeNetwork>[],
        null,
        capture.attempts,
        HashcatCaptureStatus.unsuccessful,
        const <HashcatFinding>[],
      ]);
    });
  });
}
