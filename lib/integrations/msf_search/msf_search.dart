import 'dart:async';

import 'package:dry_devil/integrations/msf_search/i_msf_search.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';

/// Implementación de [IMsfSearch] sobre [IProcessRunner].
///
/// `msfconsole` se arranca sin shell: la orden de búsqueda viaja como un único
/// argumento de `-x`, con la CVE ya validada. La salida se acota en memoria y
/// un timeout interrumpe el proceso para no dejarlo colgado en la Pi.
final class MsfSearch implements IMsfSearch {
  MsfSearch({
    required IProcessRunner processRunner,
    this.msfConsoleExecutable = 'msfconsole',
    this.maxOutputChars = 32 * 1024,
    this.maxOutputLines = 2000,
    this.maxResults = 50,
  }) : _processRunner = processRunner;

  final IProcessRunner _processRunner;

  /// Ejecutable buscado con `which` y usado para arrancar la búsqueda.
  final String msfConsoleExecutable;

  /// Tope de caracteres de stdout conservados.
  final int maxOutputChars;

  /// Tope de líneas de stdout conservadas.
  final int maxOutputLines;

  /// Tope de módulos devueltos.
  final int maxResults;

  static final RegExp _cvePattern = RegExp(r'^\d{4}-\d{4,7}$');
  static final RegExp _cvePrefix = RegExp(r'^cve[-\s]?', caseSensitive: false);
  static final RegExp _ansiPattern = RegExp(r'\x1B\[[0-9;]*[A-Za-z]');
  static final RegExp _modulePattern = RegExp(
    r'(?:^|\s)((?:exploit|auxiliary|post|payload)/[A-Za-z0-9._/-]+)',
    caseSensitive: false,
  );
  static final RegExp _rankPattern = RegExp(
    r'\b(excellent|great|good|normal|average|low|manual)\b',
    caseSensitive: false,
  );
  static final RegExp _disclosureDatePattern = RegExp(
    r'^(\d{4}-\d{2}-\d{2}|[.?])\s+',
  );
  static final RegExp _checkPattern = RegExp(
    r'^(Yes|No)\s+',
    caseSensitive: false,
  );

  @override
  Future<List<MsfModuleMatch>> searchCve(
    String cve, {
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final normalized = _normalizeCve(cve);
    if (normalized == null) return const <MsfModuleMatch>[];

    final executable = await _which();
    if (executable == null) return const <MsfModuleMatch>[];

    StreamSubscription<String>? stdoutSubscription;
    StreamSubscription<String>? stderrSubscription;
    Timer? timeoutTimer;
    Timer? killTimer;
    var timedOut = false;
    final stdout = _CappedBuffer(
      maxChars: maxOutputChars,
      maxLines: maxOutputLines,
    );
    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();

    try {
      final activeHandle = await _processRunner.start(executable, <String>[
        '-q',
        '-x',
        'search cve:$normalized; exit -y',
      ]);
      stdoutSubscription = activeHandle.stdoutLines.listen(
        stdout.add,
        onError: (Object _) {},
        onDone: () {
          if (!stdoutDone.isCompleted) stdoutDone.complete();
        },
      );
      stderrSubscription = activeHandle.stderrLines.listen(
        (_) {},
        onError: (Object _) {},
        onDone: () {
          if (!stderrDone.isCompleted) stderrDone.complete();
        },
      );
      timeoutTimer = Timer(timeout, () {
        timedOut = true;
        activeHandle.interrupt();
        killTimer = Timer(const Duration(seconds: 5), activeHandle.kill);
      });

      final exitCode = await activeHandle.exitCode.timeout(
        timeout + const Duration(seconds: 6),
        onTimeout: () {
          activeHandle.kill();
          return -1;
        },
      );
      // El proceso ya terminó: cancelar los timers para que un kill tardío no
      // marque `timedOut` sobre una corrida ya cerrada.
      final activeTimeoutTimer = timeoutTimer;
      activeTimeoutTimer.cancel();
      timeoutTimer = null;
      killTimer?.cancel();
      killTimer = null;
      // Drena el stdout ya emitido antes de cerrar las suscripciones.
      await Future.wait<void>([stdoutDone.future, stderrDone.future])
          .timeout(const Duration(seconds: 2), onTimeout: () => const <void>[]);
      if (timedOut || exitCode != 0) return const <MsfModuleMatch>[];
      return _parse(stdout.toString());
    } catch (_) {
      return const <MsfModuleMatch>[];
    } finally {
      timeoutTimer?.cancel();
      killTimer?.cancel();
      await stdoutSubscription?.cancel();
      await stderrSubscription?.cancel();
    }
  }

  /// Quita el prefijo `CVE-` y valida el formato `YYYY-NNNN`. Devuelve `null`
  /// si la entrada no es una CVE utilizable como argumento.
  String? _normalizeCve(String cve) {
    final withoutPrefix = cve.trim().replaceFirst(_cvePrefix, '');
    return _cvePattern.hasMatch(withoutPrefix) ? withoutPrefix : null;
  }

  Future<String?> _which() async {
    try {
      final result = await _processRunner.run('which', <String>[
        msfConsoleExecutable,
      ]);
      if (!result.isSuccess) return null;
      final path = result.stdoutTrimmed.split('\n').first.trim();
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  /// Parsea la tabla de `search`: en cada línea busca un token de módulo y
  /// extrae ranking y descripción de forma tolerante a columnas.
  List<MsfModuleMatch> _parse(String output) {
    final matches = <MsfModuleMatch>[];
    final seen = <String>{};
    for (final rawLine in output.split('\n')) {
      final line = rawLine.replaceAll(_ansiPattern, '').trimRight();
      final match = _modulePattern.firstMatch(line);
      if (match == null) continue;
      final modulePath = match.group(1)!;
      if (modulePath.endsWith('/')) continue;
      if (!seen.add(modulePath)) continue;

      final rest = line.substring(match.end).trim();
      matches.add(
        MsfModuleMatch(
          modulePath: modulePath,
          label: _label(rest),
          rank: _rank(rest),
        ),
      );
      if (matches.length >= maxResults) break;
    }
    return List<MsfModuleMatch>.unmodifiable(matches);
  }

  String? _rank(String rest) {
    final match = _rankPattern.firstMatch(rest);
    if (match == null || match.start > 32) return null;
    return match.group(1)!.toLowerCase();
  }

  String? _label(String rest) {
    if (rest.isEmpty) return null;
    var text = rest.replaceFirst(_disclosureDatePattern, '').trim();
    final rankMatch = _rankPattern.firstMatch(text);
    if (rankMatch != null && rankMatch.start <= 32) {
      text = text.substring(rankMatch.end).trim();
      text = text.replaceFirst(_checkPattern, '').trim();
    }
    if (text.isEmpty) return null;
    return text.length <= 160 ? text : '${text.substring(0, 157)}...';
  }
}

/// Acumula stdout con topes de líneas y caracteres.
final class _CappedBuffer {
  _CappedBuffer({required this.maxChars, required this.maxLines});

  final int maxChars;
  final int maxLines;
  final StringBuffer _buffer = StringBuffer();
  int _lines = 0;

  void add(String line) {
    if (_lines >= maxLines || _buffer.length >= maxChars) return;
    _lines++;
    final text = '$line\n';
    final remaining = maxChars - _buffer.length;
    _buffer.write(
      text.length <= remaining ? text : text.substring(0, remaining),
    );
  }

  @override
  String toString() => _buffer.toString();
}
