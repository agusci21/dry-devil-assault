import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/software/entities/audit_tool.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';

import '../software_test_helpers.dart';

void main() {
  test('tool metadata maps executables, arguments and packages', () {
    expect(SoftwareToolId.nmap.executable, 'nmap');
    expect(SoftwareToolId.hashcat.executable, 'hashcat');
    expect(SoftwareToolId.hcxdumptool.versionArguments, ['-v']);
    expect(SoftwareToolId.hcxpcapngtool.versionArguments, ['-v']);
    expect(SoftwareToolId.iw.versionArguments, ['--version']);
    expect(SoftwareToolId.bettercap.executable, 'bettercap');
    expect(SoftwareToolId.bettercap.versionArguments, ['-version']);
    expect(SoftwareToolId.hcxpcapngtool.packageName, 'hcxtools');
    expect(SoftwareToolId.nmap.packageName, 'nmap');
    expect(SoftwareToolId.bettercap.packageName, 'bettercap');
    expect(SoftwareToolId.hcxdumptool.label, 'hcxdumptool');
    expect(SoftwareToolId.bettercap.label, 'Bettercap');
    expect(SoftwareToolId.bettercap.isOptional, isFalse);
    expect(SoftwareToolId.yersinia.label, 'yersinia');
    expect(SoftwareToolId.yersinia.executable, 'yersinia');
    expect(SoftwareToolId.yersinia.versionArguments, ['-V']);
    expect(SoftwareToolId.yersinia.packageName, 'yersinia');
    expect(SoftwareToolId.arping.label, 'arping');
    expect(SoftwareToolId.arping.executable, 'arping');
    expect(SoftwareToolId.arping.versionArguments, ['-V']);
    expect(SoftwareToolId.arping.packageName, 'iputils-arping');
    expect(SoftwareToolId.macof.label, 'macof');
    expect(SoftwareToolId.macof.executable, 'macof');
    expect(SoftwareToolId.macof.versionArguments, ['-h']);
    expect(SoftwareToolId.macof.packageName, 'dsniff');
  });

  test('resource tools are optional and do not block startup', () {
    final report = reportWith(
      missing: {
        SoftwareToolId.yersinia,
        SoftwareToolId.arping,
        SoftwareToolId.macof,
      },
    );
    expect(SoftwareToolId.yersinia.isOptional, isTrue);
    expect(SoftwareToolId.arping.isOptional, isTrue);
    expect(SoftwareToolId.macof.isOptional, isTrue);
    expect(report.allInstalled, isTrue);
    expect(report.missing, isEmpty);
    expect(report.optionalMissing, hasLength(3));
    // Optional packages stay out of the required install set by design.
    expect(report.missingPackages, isEmpty);
    expect(report.optionalMissing.map((tool) => tool.id.packageName).toSet(), {
      'yersinia',
      'iputils-arping',
      'dsniff',
    });
  });

  test('reports missing tools and sorted unique packages', () {
    final report = reportWith(
      missing: {
        SoftwareToolId.nmap,
        SoftwareToolId.hashcat,
        SoftwareToolId.hcxdumptool,
        SoftwareToolId.hcxpcapngtool,
      },
    );
    expect(report.allInstalled, isFalse);
    expect(report.missing, hasLength(2));
    expect(report.optionalMissing, hasLength(2));
    expect(report.missingPackages, ['hashcat', 'nmap']);
    expect(report.tool(SoftwareToolId.hcxdumptool)?.id.isOptional, isTrue);
    expect(report.tool(SoftwareToolId.iw)?.installed, isTrue);
    expect(report.tool(SoftwareToolId.nmap)?.isMissing, isTrue);
  });

  test('all-installed report and equality', () {
    final report = reportWith();
    expect(report.allInstalled, isTrue);
    expect(report.missing, isEmpty);
    expect(report.missingPackages, isEmpty);
    expect(report, reportWith());
    expect(report, isNot(reportWith(missing: {SoftwareToolId.nmap})));
    expect(
      const SoftwareTool.missing(SoftwareToolId.nmap),
      const SoftwareTool(id: SoftwareToolId.nmap, installed: false),
    );
  });

  test('audit tools are optional and have their own missing list', () {
    final report = reportWith(
      auditTools: auditToolsWith(missing: {AuditToolId.nuclei}),
    );
    expect(report.allInstalled, isTrue);
    expect(report.missingAuditTools, hasLength(1));
    expect(report.missingAuditTools.first.id, AuditToolId.nuclei);
    expect(report.auditToolsInstalled, isFalse);
    expect(AuditToolId.nuclei.versionArguments, ['-version']);
    expect(AuditToolId.searchsploit.versionArguments, isEmpty);
    expect(AuditToolId.searchsploit.executable, 'searchsploit');
  });

  test('flags mismatched hcxdumptool/hcxpcapngtool versions', () {
    expect(
      reportWith(
        dumpVersion: 'hcxdumptool 7.1.2',
        convertVersion: 'hcxpcapngtool 7.1.2-96',
      ).hcxtoolsVersionsMatch,
      isTrue,
    );
    expect(
      reportWith(
        dumpVersion: 'hcxdumptool 7.1.2',
        convertVersion: 'hcxpcapngtool 6.3.5',
      ).hcxtoolsVersionsMatch,
      isFalse,
    );
    expect(
      reportWith(
        dumpVersion: 'without version',
        convertVersion: 'hcxpcapngtool 7.1.2',
      ).hcxtoolsVersionsMatch,
      isTrue,
    );
    final missing = reportWith(missing: {SoftwareToolId.hcxdumptool});
    expect(missing.hcxtoolsVersionsMatch, isTrue);
  });
}
