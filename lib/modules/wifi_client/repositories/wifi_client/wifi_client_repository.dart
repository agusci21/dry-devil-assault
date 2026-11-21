import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_error_codes.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_network.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_profile_secret.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/i_wifi_client_repository.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/connect_wifi_network_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/disconnect_wifi_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/forget_wifi_connection_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/read_wifi_profile_secret_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/read_wifi_status_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/scan_wifi_networks_query.dart';

/// `IWifiClientRepository` over [IProcessRunner] and `nmcli`.
///
/// NetworkManager owns the profiles; Dry Devil does not store the passphrase.
/// The key is forwarded as `nmcli` argv and never appears in an error detail or
/// a log line. Commands run as the interactive session user (resolved in
/// [_resolveAccount]) so the owner's keyring can supply saved PSKs.
///
/// Do not run these commands as root: see
/// `docs/features/wifi-client/lessons.md` §1.
final class WifiClientRepository implements IWifiClientRepository {
  WifiClientRepository({required IProcessRunner processRunner})
    : _processRunner = processRunner;

  static const String executable = 'nmcli';
  static const String unavailableErrorCode = 'wifi_nmcli_unavailable';
  static const String scanErrorCode = 'wifi_scan_failed';
  static const String statusErrorCode = 'wifi_status_failed';
  static const String connectErrorCode = 'wifi_connect_failed';
  static const String disconnectErrorCode = 'wifi_disconnect_failed';
  static const String forgetErrorCode = 'wifi_forget_failed';
  static const String profileSecretErrorCode = 'wifi_profile_secret_failed';

  /// Device type reported by `nmcli` for WiFi adapters.
  static const String wifiDeviceType = 'wifi';

  /// Connection type reported by `nmcli` for WiFi profiles.
  static const String wifiProfileType = '802-11-wireless';

  /// Device state meaning the interface is joined to a network.
  static const String connectedState = 'connected';

  /// Placeholder `nmcli` prints for an empty field.
  static const String emptyValue = '--';

  static const int _colon = 0x3a;
  static const int _backslash = 0x5c;

  final IProcessRunner _processRunner;

  ({String userName, int uid, String home})? _account;
  bool _accountResolved = false;

  @override
  Future<Result<List<WifiNetwork>>> scanWifiNetworks(
    ScanWifiNetworksQuery query,
  ) async {
    final arguments = <String>[
      '-t',
      '-f',
      'IN-USE,SSID,BSSID,SIGNAL,SECURITY,CHAN',
      'device',
      'wifi',
      'list',
    ];
    final interfaceName = _clean(query.interfaceName);
    if (interfaceName != null) {
      arguments.addAll(<String>['ifname', interfaceName]);
    }
    arguments.addAll(const <String>['--rescan', 'yes']);

    final scan = await _runNmcli(arguments, scanErrorCode);
    if (scan.isFailure) {
      return Failure<List<WifiNetwork>>(scan.errorOrNull!);
    }

    // The saved flag is a courtesy for the list; a failing profile read must
    // not hide the networks that were scanned successfully.
    final savedResult = await _readSavedConnections();
    final saved = savedResult.valueOrNull ?? const <String>{};

    final byKey = <String, WifiNetwork>{};
    for (final line in scan.valueOrNull!.stdout.split('\n')) {
      final network = _parseScanLine(line, saved);
      if (network == null) continue;
      final key = '${network.ssid}\u0000${network.bssid.toLowerCase()}';
      final current = byKey[key];
      if (current == null || network.signal > current.signal) {
        byKey[key] = network;
      }
    }

    final networks = byKey.values.toList()
      ..sort((a, b) {
        if (a.inUse != b.inUse) return a.inUse ? -1 : 1;
        final bySignal = b.signal.compareTo(a.signal);
        return bySignal != 0 ? bySignal : a.ssid.compareTo(b.ssid);
      });
    return Success<List<WifiNetwork>>(networks);
  }

  @override
  Future<Result<WifiStatus>> readWifiStatus(ReadWifiStatusQuery query) async {
    final devices = await _runNmcli(const <String>[
      '-t',
      '-f',
      'DEVICE,TYPE,STATE,CONNECTION',
      'device',
      'status',
    ], statusErrorCode);
    if (devices.isFailure) {
      return Failure<WifiStatus>(devices.errorOrNull!);
    }

    String? connectedInterface;
    String? activeConnection;
    for (final line in devices.valueOrNull!.stdout.split('\n')) {
      final fields = _splitNmcliLine(line);
      if (fields.length < 4) continue;
      if (fields[1].trim() != wifiDeviceType) continue;
      if (fields[2].trim() != connectedState) continue;
      connectedInterface = fields[0].trim();
      final connection = fields[3].trim();
      activeConnection = connection.isEmpty || connection == emptyValue
          ? null
          : connection;
      break;
    }

    final savedResult = await _readSavedConnections();
    if (savedResult.isFailure) {
      return Failure<WifiStatus>(savedResult.errorOrNull!);
    }

    // The IPv4 is cosmetic: a failed read must not break the status.
    String? ipAddress;
    if (connectedInterface != null) {
      final address = await _runNmcli(<String>[
        '-t',
        '-f',
        'IP4.ADDRESS',
        'device',
        'show',
        connectedInterface,
      ], statusErrorCode);
      final stdout = address.valueOrNull?.stdout ?? '';
      for (final line in stdout.split('\n')) {
        final separator = line.indexOf(':');
        if (separator <= 0) continue;
        final raw = line.substring(separator + 1).trim();
        if (raw.isEmpty) continue;
        ipAddress = raw.split('/').first;
        break;
      }
    }

    return Success<WifiStatus>(
      WifiStatus(
        interfaceName: _clean(query.interfaceName) ?? connectedInterface,
        ssid: activeConnection,
        connected: connectedInterface != null,
        ipAddress: ipAddress,
        savedConnections: savedResult.valueOrNull!.toList(growable: false),
      ),
    );
  }

  @override
  Future<Result<WifiProfileSecret>> readWifiProfileSecret(
    ReadWifiProfileSecretQuery query,
  ) async {
    final connectionName = query.connectionName.trim();
    if (connectionName.isEmpty) {
      return const Failure<WifiProfileSecret>(
        InvalidOperation(profileSecretErrorCode),
      );
    }

    // `-g` prints one raw value per line, so a PSK containing `:` survives.
    final result = await _runNmcli(<String>[
      '-s',
      '-t',
      '-g',
      '802-11-wireless.ssid,'
          '802-11-wireless-security.key-mgmt,'
          '802-11-wireless-security.psk,'
          '802-11-wireless.hidden',
      'connection',
      'show',
      connectionName,
    ], profileSecretErrorCode);
    if (result.isFailure) {
      return Failure<WifiProfileSecret>(result.errorOrNull!);
    }

    final lines = result.valueOrNull!.stdout.split('\n');
    if (lines.length < 3) {
      return const Failure<WifiProfileSecret>(
        InvalidOperation(profileSecretErrorCode),
      );
    }
    final ssid = lines[0];
    final rawSecurity = lines[1].trim();
    final rawPsk = lines[2];
    final hiddenValue = lines.length > 3 ? lines[3].trim() : '';
    if (ssid.trim().isEmpty) {
      return const Failure<WifiProfileSecret>(
        InvalidOperation(profileSecretErrorCode),
      );
    }
    final security = rawSecurity.isEmpty || rawSecurity == emptyValue
        ? 'open'
        : rawSecurity;
    final psk = rawPsk == emptyValue ? '' : rawPsk;

    return Success<WifiProfileSecret>(
      WifiProfileSecret(
        connectionName: connectionName,
        ssid: ssid,
        security: security,
        psk: psk,
        hidden: hiddenValue == 'yes' || hiddenValue == 'true',
      ),
    );
  }

  @override
  Future<Result<void>> connectWifiNetwork(ConnectWifiNetworkQuery query) async {
    final password = query.password;
    final hasPassword = password != null && password.isNotEmpty;

    final arguments = <String>['device', 'wifi', 'connect', query.ssid];
    if (hasPassword) {
      arguments.addAll(<String>['password', password]);
    }
    final interfaceName = _clean(query.interfaceName);
    if (interfaceName != null) {
      arguments.addAll(<String>['ifname', interfaceName]);
    }

    final result = await _runNmcli(
      arguments,
      connectErrorCode,
      secret: password,
    );
    if (result.isFailure) {
      final error = result.errorOrNull!;
      if (_needsSecrets(error)) {
        return const Failure<void>(
          CouldNotExecute(WifiErrorCodes.secretsRequired),
        );
      }
      return Failure<void>(error);
    }
    return const Success<void>(null);
  }

  @override
  Future<Result<void>> disconnectWifi(DisconnectWifiQuery query) async {
    var interfaceName = _clean(query.interfaceName);
    if (interfaceName == null) {
      final statusResult = await readWifiStatus(const ReadWifiStatusQuery());
      if (statusResult.isFailure) {
        return Failure<void>(statusResult.errorOrNull!);
      }
      interfaceName = _clean(statusResult.valueOrNull?.interfaceName);
    }
    if (interfaceName == null) {
      return const Failure<void>(InvalidOperation(disconnectErrorCode));
    }

    final result = await _runNmcli(<String>[
      'device',
      'disconnect',
      interfaceName,
    ], disconnectErrorCode);
    if (result.isFailure) return Failure<void>(result.errorOrNull!);
    return const Success<void>(null);
  }

  @override
  Future<Result<void>> forgetWifiConnection(
    ForgetWifiConnectionQuery query,
  ) async {
    final result = await _runNmcli(<String>[
      'connection',
      'delete',
      query.connectionName,
    ], forgetErrorCode);
    if (result.isFailure) return Failure<void>(result.errorOrNull!);
    return const Success<void>(null);
  }

  /// Runs `nmcli` as the interactive desktop user when the app is root.
  ///
  /// NetworkManager profiles are usually owned by the session user
  /// (`connection.permissions: user:<name>`) and their PSK lives in that
  /// user's keyring. Root cannot read it; the owner can. Every WiFi client
  /// command (scan, status, connect, disconnect, forget) therefore runs in the
  /// desktop session when one is available, and only falls back to root when
  /// there is no session user.
  Future<Result<CommandResult>> _runNmcli(
    List<String> arguments,
    String errorCode, {
    String? secret,
  }) async {
    final program = _nmcliPath();
    final account = await _resolveAccount();
    if (account != null && account.uid != 0 && _currentUid() == 0) {
      final result = await _runAsAccount(
        account,
        program,
        arguments,
        errorCode,
        secret: secret,
      );
      if (result.isSuccess || !_runnerUnavailable(result)) return result;
    }
    return _runExecutable(program, arguments, errorCode, secret: secret);
  }

  static String _nmcliPath() {
    for (final path in const <String>[
      '/usr/bin/nmcli',
      '/usr/sbin/nmcli',
      '/bin/nmcli',
    ]) {
      if (File(path).existsSync()) return path;
    }
    return executable;
  }

  bool _runnerUnavailable(Result<CommandResult> result) {
    final error = result.errorOrNull;
    return error is CouldNotExecute && error.code == unavailableErrorCode;
  }

  /// Account of the interactive desktop user, resolved once.
  Future<({String userName, int uid, String home})?> _resolveAccount() async {
    if (_accountResolved) return _account;
    _accountResolved = true;

    final currentUid = _currentUid();
    if (currentUid != null && currentUid != 0) {
      _account = _accountByUid(currentUid);
      return _account;
    }

    for (final envName in const <String>[
      'DRY_DEVIL_PROJECT_UID',
      'SUDO_UID',
      'PKEXEC_UID',
    ]) {
      final uid = int.tryParse(Platform.environment[envName] ?? '');
      if (uid == null || uid == 0) continue;
      final account = _accountByUid(uid);
      if (account != null) return _account = account;
    }

    for (final envName in const <String>['SUDO_USER', 'USER']) {
      final name = Platform.environment[envName]?.trim();
      if (name == null || name.isEmpty || name == 'root') continue;
      final account = _accountByName(name);
      if (account != null) return _account = account;
    }

    final owner = await _activeWifiOwner();
    if (owner != null) {
      final account = _accountByName(owner);
      if (account != null) return _account = account;
    }

    final sessionUid = await _loginctlUser();
    if (sessionUid != null && sessionUid != 0) {
      final account = _accountByUid(sessionUid);
      if (account != null) return _account = account;
    }

    final runtimeUid = _runtimeUser();
    if (runtimeUid != null && runtimeUid != 0) {
      final account = _accountByUid(runtimeUid);
      if (account != null) return _account = account;
    }
    return null;
  }

  ({String userName, int uid, String home})? _accountByUid(int uid) {
    try {
      for (final line in File('/etc/passwd').readAsLinesSync()) {
        final fields = line.split(':');
        if (fields.length < 7 || int.tryParse(fields[2]) != uid) continue;
        return (userName: fields[0], uid: uid, home: fields[5]);
      }
    } on Object {
      return null;
    }
    return null;
  }

  ({String userName, int uid, String home})? _accountByName(String userName) {
    try {
      for (final line in File('/etc/passwd').readAsLinesSync()) {
        final fields = line.split(':');
        if (fields.length < 7 || fields[0] != userName) continue;
        final uid = int.tryParse(fields[2]);
        if (uid == null) return null;
        return (userName: userName, uid: uid, home: fields[5]);
      }
    } on Object {
      return null;
    }
    return null;
  }

  int? _currentUid() {
    try {
      for (final line in File('/proc/self/status').readAsLinesSync()) {
        if (!line.startsWith('Uid:')) continue;
        final value = line.substring(4).trim().split(RegExp(r'\s+')).first;
        return int.tryParse(value);
      }
    } on Object {
      return null;
    }
    return null;
  }

  /// Owner of the active WiFi profile, when it declares one.
  Future<String?> _activeWifiOwner() async {
    final active = await _runExecutable(executable, const <String>[
      '-t',
      '-f',
      'NAME,TYPE',
      'connection',
      'show',
      '--active',
    ], statusErrorCode);
    if (active.isFailure) return null;
    String? profile;
    for (final line in active.valueOrNull!.stdout.split('\n')) {
      final fields = _splitNmcliLine(line);
      if (fields.length < 2) continue;
      if (fields.last.trim() != wifiProfileType) continue;
      profile = fields.first.trim();
      break;
    }
    if (profile == null) return null;
    final permissions = await _runExecutable(executable, <String>[
      '-t',
      '-f',
      'connection.permissions',
      'connection',
      'show',
      profile,
    ], statusErrorCode);
    if (permissions.isFailure) return null;
    return RegExp(r'user:([^,;\s]+)')
        .firstMatch(permissions.valueOrNull!.stdout)
        ?.group(1);
  }

  /// First active graphical session reported by logind.
  Future<int?> _loginctlUser() async {
    final loginctl = File('/usr/bin/loginctl').existsSync()
        ? '/usr/bin/loginctl'
        : 'loginctl';
    final sessions = await _runExecutable(loginctl, const <String>[
      'list-sessions',
      '--no-legend',
    ], statusErrorCode);
    if (sessions.isFailure) return null;
    for (final line in sessions.valueOrNull!.stdout.split('\n')) {
      final id = line.trim().split(RegExp(r'\s+')).first;
      if (id.isEmpty) continue;
      final detail = await _runExecutable(loginctl, <String>[
        'show-session',
        id,
        '-p',
        'Active',
        '-p',
        'Type',
        '-p',
        'User',
      ], statusErrorCode);
      if (detail.isFailure) continue;
      var active = false;
      var graphical = false;
      int? uid;
      for (final prop in detail.valueOrNull!.stdout.split('\n')) {
        final separator = prop.indexOf('=');
        if (separator <= 0) continue;
        final key = prop.substring(0, separator).trim();
        final value = prop.substring(separator + 1).trim();
        switch (key) {
          case 'Active':
            active = value == 'yes';
          case 'Type':
            graphical = value == 'x11' || value == 'wayland';
          case 'User':
            uid = int.tryParse(value);
        }
      }
      if (active && graphical && uid != null && uid != 0) return uid;
    }
    return null;
  }

  /// Last-resort desktop user: a `/run/user/<uid>` with a session bus.
  int? _runtimeUser() {
    try {
      final dirs =
          Directory('/run/user').listSync().whereType<Directory>().toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      for (final dir in dirs) {
        final uid = int.tryParse(dir.path.split('/').last);
        if (uid == null || uid == 0) continue;
        if (File('${dir.path}/bus').existsSync()) return uid;
      }
    } on Object {
      return null;
    }
    return null;
  }

  /// Runs [program] inside the account's session so its keyring is reachable.
  Future<Result<CommandResult>> _runAsAccount(
    ({String userName, int uid, String home}) account,
    String program,
    List<String> arguments,
    String errorCode, {
    String? secret,
  }) async {
    final command = <String>[
      '/usr/bin/env',
      'HOME=${account.home}',
      'XDG_RUNTIME_DIR=/run/user/${account.uid}',
      'DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${account.uid}/bus',
      program,
      ...arguments,
    ];
    final runuserPath = File('/usr/sbin/runuser').existsSync()
        ? '/usr/sbin/runuser'
        : 'runuser';
    final viaRunuser = await _runExecutable(
      runuserPath,
      <String>['-u', account.userName, '--', ...command],
      errorCode,
      secret: secret,
    );
    if (viaRunuser.isSuccess || !_runnerUnavailable(viaRunuser)) {
      return viaRunuser;
    }
    // Fallback for systems without `runuser`.
    return _runExecutable(
      'sudo',
      <String>['-n', '-u', account.userName, '-H', '--', ...command],
      errorCode,
      secret: secret,
    );
  }

  Future<Result<CommandResult>> _runExecutable(
    String program,
    List<String> arguments,
    String errorCode, {
    String? secret,
  }) async {
    try {
      final result = await _processRunner.run(program, arguments);
      if (result.isSuccess) return Success<CommandResult>(result);
      return Failure<CommandResult>(
        CouldNotExecute(errorCode, details: _details(result, secret: secret)),
      );
    } on ProcessException catch (error) {
      // `ProcessException` can carry the argv; expose only its type so the
      // passphrase never reaches a log or an API response.
      return Failure<CommandResult>(
        CouldNotExecute(unavailableErrorCode, details: '${error.runtimeType}'),
      );
    } catch (error) {
      return Failure<CommandResult>(
        CouldNotExecute(errorCode, details: '${error.runtimeType}'),
      );
    }
  }

  /// Reads the WiFi profiles saved by NetworkManager.
  Future<Result<Set<String>>> _readSavedConnections() async {
    final result = await _runNmcli(const <String>[
      '-t',
      '-f',
      'NAME,TYPE',
      'connection',
      'show',
    ], statusErrorCode);
    if (result.isFailure) {
      return Failure<Set<String>>(result.errorOrNull!);
    }

    final names = <String>{};
    for (final line in result.valueOrNull!.stdout.split('\n')) {
      final fields = _splitNmcliLine(line);
      if (fields.length < 2) continue;
      final type = fields.last.trim();
      if (type != wifiProfileType && type != wifiDeviceType) continue;
      final name = fields.first.trim();
      if (name.isEmpty) continue;
      names.add(name);
    }
    return Success<Set<String>>(names);
  }

  /// Maps one `IN-USE,SSID,BSSID,SIGNAL,SECURITY,CHAN` row.
  static WifiNetwork? _parseScanLine(String line, Set<String> saved) {
    final fields = _splitNmcliLine(line);
    if (fields.length < 6) return null;
    final ssid = fields[1].trim();
    if (ssid.isEmpty) return null;
    final bssid = fields[2].trim();
    if (bssid.isEmpty) return null;
    final signal = int.tryParse(fields[3].trim());
    if (signal == null) return null;
    final security = fields.sublist(4, fields.length - 1).join(':').trim();
    final channel = int.tryParse(fields.last.trim());
    return WifiNetwork(
      ssid: ssid,
      bssid: bssid,
      signal: signal.clamp(0, 100).toInt(),
      security: security == emptyValue ? '' : security,
      channel: channel,
      inUse: fields[0].trim() == '*',
      saved: saved.contains(ssid),
    );
  }

  /// `nmcli -t` separates fields with an unescaped `:` and escapes literal
  /// `:`/`\` as `\:`/`\\`. The returned values are already unescaped.
  static List<String> _splitNmcliLine(String line) {
    final fields = <String>[];
    final buffer = StringBuffer();
    var escaped = false;
    for (final code in line.codeUnits) {
      if (escaped) {
        buffer.writeCharCode(code);
        escaped = false;
      } else if (code == _backslash) {
        escaped = true;
      } else if (code == _colon) {
        fields.add(buffer.toString());
        buffer.clear();
      } else {
        buffer.writeCharCode(code);
      }
    }
    if (escaped) buffer.writeCharCode(_backslash);
    fields.add(buffer.toString());
    return fields;
  }

  /// Returns the trimmed value, or `null` when it is empty.
  static String? _clean(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// `nmcli` asked for a secret the process cannot acquire. This happens when
  /// the profile's PSK is agent-owned (desktop keyring) and the app runs as
  /// root: the operator must type it once and retry.
  static bool _needsSecrets(AppError error) {
    if (error is! CouldNotExecute) return false;
    final details = error.details?.toLowerCase() ?? '';
    return details.contains('secretos') || details.contains('secrets');
  }

  /// Error detail: trimmed stderr when present, otherwise the exit code.
  ///
  /// When a passphrase was part of the command, any echo of it is redacted
  /// before the detail escapes the repository.
  static String _details(CommandResult result, {String? secret}) {
    final detail = result.stderrTrimmed.isEmpty
        ? 'exit_code=${result.exitCode}'
        : result.stderrTrimmed;
    if (secret == null || secret.isEmpty) return detail;
    return detail.replaceAll(secret, '***');
  }
}
