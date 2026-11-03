import 'dart:io';

import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/vuln_tools/i_vuln_tool_probe.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Comprueba si un archivo existe. Inyectable para poder sustituirlo en tests.
typedef VulnFileExists = bool Function(String path);

bool _defaultFileExists(String path) => File(path).existsSync();

/// Implementación de [IVulnToolProbe] basada en `which` y en la existencia del
/// script NSE de vulners.
///
/// OpenVAS/GVM se reporta como `requiresConfig` (o `unavailable` si faltan los
/// clientes): esta sonda no ejecuta `gvm-cli`, `omp` ni ningún proceso de GVM.
final class VulnToolProbe implements IVulnToolProbe {
  VulnToolProbe({
    required IProcessRunner processRunner,
    this.vulnersScriptPath = defaultVulnersScriptPath,
    VulnFileExists fileExists = _defaultFileExists,
  }) : _processRunner = processRunner,
       _fileExists = fileExists;

  /// Ruta estándar del script NSE que consulta la base de datos de Vulners.
  static const String defaultVulnersScriptPath =
      '/usr/share/nmap/scripts/vulners.nse';

  final IProcessRunner _processRunner;
  final String vulnersScriptPath;
  final VulnFileExists _fileExists;

  @override
  Future<VulnToolStatus> probeDetection(VulnDetectionTool tool) async {
    return switch (tool) {
      VulnDetectionTool.naabu => _simpleStatus(tool, await _which('naabu')),
      VulnDetectionTool.webProbe => _webProbeStatus(),
      VulnDetectionTool.nuclei => _simpleStatus(tool, await _which('nuclei')),
      VulnDetectionTool.nikto => _simpleStatus(tool, await _which('nikto')),
      VulnDetectionTool.wapiti => _simpleStatus(tool, await _which('wapiti')),
      VulnDetectionTool.nmapVuln => _nmapStatus(await _which('nmap')),
      VulnDetectionTool.nmapVulners => _vulnersStatus(await _which('nmap')),
      VulnDetectionTool.openVas => _openVasStatus(
        await _whichFirst(const ['gvm-cli', 'omp']),
      ),
    };
  }

  @override
  Future<List<VulnToolStatus>> probeAllDetection() async {
    final nmapPath = await _which('nmap');
    final naabuPath = await _which('naabu');
    final nucleiPath = await _which('nuclei');
    final niktoPath = await _which('nikto');
    final wapitiPath = await _which('wapiti');
    final gvmPath = await _whichFirst(const ['gvm-cli', 'omp']);
    return <VulnToolStatus>[
      _simpleStatus(VulnDetectionTool.naabu, naabuPath),
      _webProbeStatus(),
      _simpleStatus(VulnDetectionTool.nuclei, nucleiPath),
      _simpleStatus(VulnDetectionTool.nikto, niktoPath),
      _simpleStatus(VulnDetectionTool.wapiti, wapitiPath),
      _nmapStatus(nmapPath),
      _vulnersStatus(nmapPath),
      _openVasStatus(gvmPath),
    ];
  }

  @override
  Future<VulnToolStatus> probeExploit(VulnExploitTool tool) async {
    return switch (tool) {
      VulnExploitTool.metasploit => _metasploitStatus(
        await _which('msfconsole'),
      ),
      VulnExploitTool.nmapNse => _nmapNseStatus(await _which('nmap')),
    };
  }

  @override
  Future<List<VulnToolStatus>> probeAllExploit() async {
    final msfPath = await _which('msfconsole');
    final nmapPath = await _which('nmap');
    return <VulnToolStatus>[
      _metasploitStatus(msfPath),
      _nmapNseStatus(nmapPath),
    ];
  }

  VulnToolStatus _metasploitStatus(String? msfPath) {
    const tool = VulnExploitTool.metasploit;
    if (msfPath == null) {
      return VulnToolStatus(
        id: tool.name,
        label: tool.label,
        state: VulnToolState.unavailable,
        detail: 'Instala Metasploit Framework (msfconsole).',
      );
    }
    return VulnToolStatus(
      id: tool.name,
      label: tool.label,
      state: VulnToolState.available,
      executablePath: msfPath,
    );
  }

  VulnToolStatus _nmapNseStatus(String? nmapPath) {
    const tool = VulnExploitTool.nmapNse;
    if (nmapPath == null) {
      return VulnToolStatus(
        id: tool.name,
        label: tool.label,
        state: VulnToolState.unavailable,
        detail: 'Instala nmap (sudo apt install nmap).',
      );
    }
    return VulnToolStatus(
      id: tool.name,
      label: tool.label,
      state: VulnToolState.available,
      executablePath: nmapPath,
    );
  }

  VulnToolStatus _webProbeStatus() {
    const tool = VulnDetectionTool.webProbe;
    return VulnToolStatus(
      id: tool.name,
      label: tool.label,
      state: VulnToolState.available,
      detail: 'Paso interno: no requiere software externo.',
    );
  }

  VulnToolStatus _simpleStatus(VulnDetectionTool tool, String? path) {
    if (path == null) {
      return VulnToolStatus(
        id: tool.name,
        label: tool.label,
        state: VulnToolState.unavailable,
        detail: tool.installHint,
      );
    }
    return VulnToolStatus(
      id: tool.name,
      label: tool.label,
      state: VulnToolState.available,
      executablePath: path,
    );
  }

  VulnToolStatus _nmapStatus(String? nmapPath) {
    const tool = VulnDetectionTool.nmapVuln;
    if (nmapPath == null) {
      return VulnToolStatus(
        id: tool.name,
        label: tool.label,
        state: VulnToolState.unavailable,
        detail: 'Instala nmap (sudo apt install nmap).',
      );
    }
    return VulnToolStatus(
      id: tool.name,
      label: tool.label,
      state: VulnToolState.available,
      executablePath: nmapPath,
    );
  }

  VulnToolStatus _vulnersStatus(String? nmapPath) {
    const tool = VulnDetectionTool.nmapVulners;
    if (nmapPath == null) {
      return VulnToolStatus(
        id: tool.name,
        label: tool.label,
        state: VulnToolState.unavailable,
        detail: 'Instala nmap (sudo apt install nmap).',
      );
    }
    if (!_scriptExists(vulnersScriptPath)) {
      return VulnToolStatus(
        id: tool.name,
        label: tool.label,
        state: VulnToolState.requiresConfig,
        detail:
            'Falta el script vulners.nse en $vulnersScriptPath. '
            'Instálalo con el paquete de scripts NSE de nmap.',
        executablePath: nmapPath,
      );
    }
    return VulnToolStatus(
      id: tool.name,
      label: tool.label,
      state: VulnToolState.available,
      executablePath: nmapPath,
    );
  }

  VulnToolStatus _openVasStatus(String? gvmPath) {
    const tool = VulnDetectionTool.openVas;
    if (gvmPath == null) {
      return VulnToolStatus(
        id: tool.name,
        label: tool.label,
        state: VulnToolState.unavailable,
        detail: 'Instala GVM/OpenVAS (gvm-cli u omp) y configura el socket de gvmd.',
      );
    }
    return VulnToolStatus(
      id: tool.name,
      label: tool.label,
      state: VulnToolState.requiresConfig,
      detail:
          'gvm-cli detectado, pero falta configurar el socket de gvmd y las '
          'credenciales antes de usar OpenVAS.',
      executablePath: gvmPath,
    );
  }

  bool _scriptExists(String path) {
    try {
      return _fileExists(path);
    } catch (_) {
      return false;
    }
  }

  Future<String?> _which(String executable) async {
    try {
      final result = await _processRunner.run('which', [executable]);
      if (!result.isSuccess) return null;
      final path = result.stdoutTrimmed;
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _whichFirst(List<String> executables) async {
    for (final executable in executables) {
      final path = await _which(executable);
      if (path != null) return path;
    }
    return null;
  }
}
