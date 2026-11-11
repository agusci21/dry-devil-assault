import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_cubit.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_context.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_profile.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_seed.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_step_control.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_step_execution.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/i_exploit_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/discover_exploits/discover_exploits_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/discover_exploits/discover_exploits_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/run_exploit/run_exploit_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/run_exploit/run_exploit_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/suggest_exploits/suggest_exploits_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/suggest_exploits/suggest_exploits_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_history/i_vulnerability_history_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_history/input_output/save_vuln_scan/save_vuln_scan_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_history/input_output/save_vuln_scan/save_vuln_scan_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/i_vuln_scan_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/detect_tools/detect_tools_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/detect_tools/detect_tools_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/parse_findings/parse_vuln_findings_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/parse_findings/parse_vuln_findings_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/start_scan/start_vuln_scan_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/start_scan/start_vuln_scan_output.dart';

const _available = <VulnToolStatus>[
  VulnToolStatus(id: 'naabu', label: 'Naabu', state: VulnToolState.available),
  VulnToolStatus(
    id: 'webProbe',
    label: 'Descubrir webs',
    state: VulnToolState.available,
  ),
  VulnToolStatus(id: 'nuclei', label: 'Nuclei', state: VulnToolState.available),
  VulnToolStatus(id: 'nikto', label: 'Nikto', state: VulnToolState.available),
  VulnToolStatus(id: 'wapiti', label: 'Wapiti', state: VulnToolState.available),
  VulnToolStatus(
    id: 'nmapVuln',
    label: 'Nmap NSE vuln',
    state: VulnToolState.available,
  ),
  VulnToolStatus(
    id: 'nmapVulners',
    label: 'Nmap vulners',
    state: VulnToolState.available,
  ),
  VulnToolStatus(
    id: 'openVas',
    label: 'OpenVAS',
    state: VulnToolState.available,
  ),
];

final class _FakeVulnScanService implements IVulnScanService {
  @override
  Future<DetectToolsOutput> detectTools([
    DetectToolsInput input = const DetectToolsInput(),
  ]) async => const DetectToolsSuccess(_available);

  @override
  Future<StartVulnScanOutput> start(StartVulnScanInput input) async =>
      throw UnimplementedError();

  @override
  Future<ParseVulnFindingsOutput> findings(
    ParseVulnFindingsInput input,
  ) async => throw UnimplementedError();

  @override
  Future<VulnStepExecution> runStep({
    required VulnDetectionTool tool,
    required VulnTarget target,
    required VulnScanContext context,
    required VulnStepControl control,
    required void Function(String line) onLog,
    void Function(double? progress)? onProgress,
  }) async => throw UnimplementedError();
}

final class _FakeExploitService implements IExploitService {
  @override
  Future<List<VulnToolStatus>> detectTools() async => const [];

  @override
  Future<DiscoverExploitsOutput> discover(DiscoverExploitsInput input) async =>
      const DiscoverExploitsSuccess([]);

  @override
  Future<SuggestExploitsOutput> suggest(SuggestExploitsInput input) async =>
      const SuggestExploitsSuccess([]);

  @override
  Future<RunExploitOutput> run(RunExploitInput input) async =>
      throw UnimplementedError();
}

final class _FakeHistoryService implements IVulnerabilityHistoryService {
  @override
  Future<SaveVulnScanOutput> save(SaveVulnScanInput input) async =>
      const SaveVulnScanSuccess();
}

VulnerabilitiesCubit _cubit() {
  return VulnerabilitiesCubit(
    vulnScanService: _FakeVulnScanService(),
    exploitService: _FakeExploitService(),
    historyService: _FakeHistoryService(),
  );
}

void main() {
  test('applySeed precarga el host y el perfil profundo', () async {
    final cubit = _cubit();
    addTearDown(cubit.close);
    const finding = VulnFinding(
      host: '192.168.1.10',
      port: 80,
      protocol: 'tcp',
      scriptId: 'http-vuln-test',
      title: 'Hallazgo NSE',
      severity: VulnSeverity.high,
    );
    const seed = VulnScanSeed(
      address: '192.168.1.10',
      hostname: 'router.local',
      openTcpPorts: [22, 80, 443],
      webPorts: [80, 443],
      probeHttps: true,
      findings: [finding],
    );

    await cubit.applySeed(seed);

    expect(cubit.state.target.toNmapText(), '192.168.1.10');
    expect(cubit.state.seed, seed);
    expect(cubit.state.profile, VulnScanProfile.deep);
    expect(cubit.state.deepScan, isTrue);
    expect(cubit.state.scanPortsText, '22,80,443');
    expect(cubit.state.webPortsText, '80,443');
    expect(cubit.state.probeHttps, isTrue);
    expect(cubit.state.findings, [finding]);
    expect(cubit.state.openPorts, [22, 80, 443]);
    expect(cubit.state.detectionPlan, [
      VulnDetectionTool.webProbe,
      VulnDetectionTool.nuclei,
      VulnDetectionTool.nikto,
      VulnDetectionTool.wapiti,
      VulnDetectionTool.nmapVuln,
    ]);
    expect(cubit.state.detectionPlan, isNot(contains(VulnDetectionTool.naabu)));

    cubit.toggleDetectionTool(VulnDetectionTool.wapiti);

    expect(cubit.state.profile, isNull);
    expect(cubit.state.deepScan, isTrue);
  });

  test('applySeed sin webs deja solo Nmap y avisa', () async {
    final cubit = _cubit();
    addTearDown(cubit.close);
    const seed = VulnScanSeed(
      address: '192.168.1.20',
      openTcpPorts: [22],
      webPorts: [],
      probeHttps: false,
    );

    await cubit.applySeed(seed);

    expect(cubit.state.detectionPlan, [VulnDetectionTool.nmapVuln]);
    expect(cubit.state.message, contains('no reportó servicios web'));
  });

  test('applyProfile cambia el plan y conserva el seed', () async {
    final cubit = _cubit();
    addTearDown(cubit.close);
    const seed = VulnScanSeed(
      address: '192.168.1.30',
      openTcpPorts: [22, 80],
      webPorts: [80],
      probeHttps: false,
    );
    await cubit.applySeed(seed);

    cubit.applyProfile(VulnScanProfile.openVas);

    expect(cubit.state.profile, VulnScanProfile.openVas);
    expect(cubit.state.deepScan, isFalse);
    expect(cubit.state.detectionPlan, [VulnDetectionTool.openVas]);
    expect(cubit.state.seed, seed);

    cubit.applyProfile(VulnScanProfile.quick);

    expect(cubit.state.profile, VulnScanProfile.quick);
    expect(cubit.state.detectionPlan, [
      VulnDetectionTool.nuclei,
      VulnDetectionTool.nmapVuln,
    ]);
  });

  test('cambiar el objetivo descarta el seed y el perfil', () async {
    final cubit = _cubit();
    addTearDown(cubit.close);
    const seed = VulnScanSeed(
      address: '192.168.1.40',
      openTcpPorts: [80],
      webPorts: [80],
      probeHttps: false,
    );
    await cubit.applySeed(seed);

    cubit.setTarget(const VulnTarget([10, 0, 0, 1]));

    expect(cubit.state.seed, isNull);
    expect(cubit.state.profile, isNull);
    expect(cubit.state.target.toNmapText(), '10.0.0.1');
    expect(cubit.state.openPorts, isEmpty);
    expect(cubit.state.findings, isEmpty);
  });
}
