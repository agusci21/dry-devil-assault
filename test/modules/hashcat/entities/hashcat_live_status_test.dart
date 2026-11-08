import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_status_parser.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_live_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';

const _line = HashcatConsoleLine(
  text: 'Status...........: Running',
  isError: false,
);
const _error = HashcatConsoleLine(text: 'warning', isError: true);
const _finding = HashcatFinding(hash: 'abc', password: 'secreto');

const _wordlist = HashcatWordlist(
  name: 'rockyou.txt',
  path: '/words/rockyou.txt',
  source: HashcatWordlistSource.system,
  sizeBytes: 100,
);

void main() {
  group('HashcatConsoleLine', () {
    test('expone texto, marca de error y equatable', () {
      expect(_line.text, 'Status...........: Running');
      expect(_line.isError, isFalse);
      expect(_error.isError, isTrue);
      expect(
        _line,
        const HashcatConsoleLine(
          text: 'Status...........: Running',
          isError: false,
        ),
      );
      expect(_line, isNot(_error));
      expect(_line.props, <Object?>['Status...........: Running', false]);
    });
  });

  group('HashcatWordlistCatalog', () {
    test('conserva diccionarios y candidatos', () {
      const catalog = HashcatWordlistCatalog(
        wordlists: [_wordlist],
        ssidCandidates: ['Casa', 'casa123'],
      );

      expect(catalog.wordlists, <HashcatWordlist>[_wordlist]);
      expect(catalog.ssidCandidates, <String>['Casa', 'casa123']);
      expect(catalog.ssidCandidateCount, 2);
      expect(catalog.props, <Object?>[
        <HashcatWordlist>[_wordlist],
        <String>['Casa', 'casa123'],
      ]);
      expect(
        catalog,
        const HashcatWordlistCatalog(
          wordlists: [_wordlist],
          ssidCandidates: ['Casa', 'casa123'],
        ),
      );
      expect(catalog, isNot(const HashcatWordlistCatalog(wordlists: [])));
    });

    test('por defecto no tiene candidatos', () {
      const catalog = HashcatWordlistCatalog(wordlists: [_wordlist]);
      expect(catalog.ssidCandidates, isEmpty);
      expect(catalog.ssidCandidateCount, 0);
    });
  });

  group('HashcatLiveStatus', () {
    test('sin snapshot el progreso es cero', () {
      const status = HashcatLiveStatus(
        jobId: 'job-1',
        status: HashcatJobStatus.running,
        lines: [_line],
        fromLine: 0,
        nextLine: 1,
        truncated: false,
      );

      expect(status.fraction, 0);
      expect(status.findings, isEmpty);
      expect(status.paused, isFalse);
      expect(status.exitCode, isNull);
    });

    test('usa el progreso del snapshot', () {
      const status = HashcatLiveStatus(
        jobId: 'job-1',
        status: HashcatJobStatus.completed,
        lines: [_line, _error],
        fromLine: 2,
        nextLine: 4,
        truncated: true,
        snapshot: HashcatStatusSnapshot(progressDone: 1, progressTotal: 4),
        findings: [_finding],
        exitCode: 0,
        paused: true,
      );

      expect(status.fraction, 0.25);
      expect(status.lines, <HashcatConsoleLine>[_line, _error]);
      expect(status.truncated, isTrue);
      expect(status.findings, <HashcatFinding>[_finding]);
      expect(status.exitCode, 0);
      expect(status.paused, isTrue);
      expect(
        status,
        const HashcatLiveStatus(
          jobId: 'job-1',
          status: HashcatJobStatus.completed,
          lines: [_line, _error],
          fromLine: 2,
          nextLine: 4,
          truncated: true,
          snapshot: HashcatStatusSnapshot(progressDone: 1, progressTotal: 4),
          findings: [_finding],
          exitCode: 0,
          paused: true,
        ),
      );
      expect(
        status,
        isNot(
          const HashcatLiveStatus(
            jobId: 'job-2',
            status: HashcatJobStatus.completed,
            lines: [],
            fromLine: 0,
            nextLine: 0,
            truncated: false,
          ),
        ),
      );
    });
  });
}
