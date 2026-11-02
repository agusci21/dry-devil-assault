import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/entities/router_probe_policy.dart';
import 'package:dry_devil/integrations/router_admin/i_router_admin_probe.dart';
import 'package:dry_devil/integrations/router_admin/i_router_browser_audit.dart';

/// Sonda HTTP/HTTPS de sólo lectura contra el panel del gateway.
///
/// No ejecuta acciones del router, no envía formularios de configuración y no
/// conserva contraseñas: sólo intenta autenticarse, registra el usuario y el
/// método, y descarta la contraseña en memoria.
final class RouterAdminProbe implements IRouterAdminProbe {
  RouterAdminProbe({
    IRouterBrowserAudit? browser,
    this.timeout = const Duration(seconds: 4),
  }) : _browser = browser;

  final IRouterBrowserAudit? _browser;
  final Duration timeout;

  static const int _maxBodyBytes = 64 * 1024;
  static const String _userAgent =
      'Mozilla/5.0 (X11; Linux x86_64) DryDevilRouterAudit/1.0';

  static const List<(int, bool)> _endpoints = [
    (80, false),
    (8080, false),
    (443, true),
    (8443, true),
  ];

  static const List<String> _commonUsers = [
    'admin',
    'root',
    'user',
    'support',
    'telecomadmin',
    'ubnt',
  ];

  static const List<String> _dictionary = [
    'admin',
    'password',
    '1234',
    'admin123',
    '12345',
    '123456',
    '',
    'root',
    'guest',
    'user',
    'support',
    'default',
    'changeme',
    'letmein',
    'qwerty',
    'router',
    'wifi',
    'internet',
    'telecomadmin',
    'admintelecom',
    'ubnt',
    'P@ssw0rd',
    'password1',
    '12345678',
    '123456789',
  ];

  static const Map<String, List<(String, String)>> _vendorDefaults = {
    'TP-Link': [
      ('admin', 'admin'),
      ('admin', ''),
      ('admin', '1234'),
      ('admin', 'password'),
    ],
    'D-Link': [('admin', ''), ('admin', 'admin'), ('admin', '1234')],
    'Netgear': [('admin', 'password'), ('admin', '1234'), ('admin', '')],
    'Huawei': [
      ('admin', 'admin'),
      ('telecomadmin', 'admintelecom'),
      ('root', 'admin'),
      ('admin', ''),
    ],
    'ZTE': [('admin', 'admin'), ('admin', ''), ('user', 'user')],
    'MikroTik': [('admin', ''), ('admin', 'admin')],
    'Ubiquiti': [('ubnt', 'ubnt'), ('admin', 'admin')],
    'Asus': [('admin', 'admin'), ('admin', 'password')],
    'Linksys': [('admin', 'admin'), ('admin', '')],
    'Tenda': [('admin', 'admin'), ('admin', '')],
  };

  @override
  Future<RouterAdminProbeRaw> probe(
    String gateway, {
    List<String> dictionary = const [],
    RouterProbePolicy policy = const RouterProbePolicy(),
  }) async {
    final deadline = DateTime.now().add(policy.deadline);
    final panels = <RouterAdminPanelRaw>[];
    String? vendor;
    for (final (port, secure) in _endpoints) {
      final panel = await _probePort(
        gateway,
        port,
        secure,
        dictionary,
        policy,
        deadline,
      );
      if (panel == null) continue;
      panels.add(panel);
      vendor ??= panel.vendor;
    }
    return RouterAdminProbeRaw(
      gateway: gateway,
      vendor: vendor,
      panels: panels,
    );
  }

  Future<RouterAdminPanelRaw?> _probePort(
    String gateway,
    int port,
    bool secure,
    List<String> dictionary,
    RouterProbePolicy policy,
    DateTime deadline,
  ) async {
    final client = HttpClient()..connectionTimeout = timeout;
    if (secure) {
      // El panel local puede usar un certificado autofirmado. La sonda es de
      // sólo lectura y el gateway ya fue validado como IPv4 privada.
      client.badCertificateCallback = (_, _, _) => true;
    }
    final cookies = <String, String>{};

    try {
      final uri = Uri.parse('${secure ? 'https' : 'http'}://$gateway:$port/');
      final request = await client.getUrl(uri).timeout(timeout);
      request.followRedirects = true;
      request.maxRedirects = 3;
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set(HttpHeaders.refererHeader, uri.toString());
      final response = await request.close().timeout(timeout);
      final body = await _readBody(response).timeout(timeout);
      _absorbCookies(response.headers, cookies);
      final status = response.statusCode;
      final wwwAuth = response.headers.value(HttpHeaders.wwwAuthenticateHeader);
      final basicAuth = wwwAuth?.toLowerCase().contains('basic') ?? false;
      final title = _title(body);
      final vendor = _detectVendor(body, response, title);
      final loginShell = _looksLikeLoginShell(body);
      final loginForm = _looksLikeLogin(body);
      final form = _extractLoginForm(body, uri);
      final adminPage = _looksLikeAdminPage(body);
      final accessibleWithoutAuth =
          status >= 200 &&
          status < 300 &&
          !basicAuth &&
          !loginForm &&
          !loginShell &&
          adminPage;

      var cracked = false;
      String? crackedUser;
      String? crackedMethod;
      var attempts = 0;

      final candidates = _candidates(vendor, dictionary, policy.maxAttempts);
      if (basicAuth) {
        final result = await _tryBasic(
          client,
          uri,
          candidates,
          policy.attemptDelay,
          deadline,
        );
        cracked = result.$1 != null;
        crackedUser = result.$1;
        crackedMethod = result.$2;
        attempts = result.$3;
      } else if (form != null) {
        final result = await _tryForm(
          client,
          form,
          cookies,
          candidates,
          policy.attemptDelay,
          deadline,
        );
        cracked = result.$1 != null;
        crackedUser = result.$1;
        crackedMethod = result.$2;
        attempts = result.$3;
      }

      var bruteForceUnsupported =
          !basicAuth && form == null && (loginShell || loginForm);

      if (bruteForceUnsupported &&
          policy.usesBrowser &&
          _browser != null &&
          policy.browserAttempts > 0 &&
          DateTime.now().isBefore(deadline)) {
        // En los paneles SPA el usuario suele no existir (login sólo con
        // contraseña), así que se prioriza cubrir contraseñas antes que
        // multiplicar usuarios.
        final browserCandidates = _browserCandidates(
          vendor,
          dictionary,
          policy.browserAttempts,
        );
        final browserResult = await _tryBrowser(
          '${secure ? 'https' : 'http'}://$gateway:$port/',
          browserCandidates,
          deadline,
        );
        if (browserResult.$1 != null) {
          cracked = true;
          crackedUser = browserResult.$1;
          crackedMethod = browserResult.$2;
          attempts = browserResult.$3;
          bruteForceUnsupported = false;
        } else {
          attempts = browserResult.$3;
        }
      }

      return RouterAdminPanelRaw(
        port: port,
        secure: secure,
        statusCode: status,
        server: response.headers.value(HttpHeaders.serverHeader),
        title: title,
        vendor: vendor,
        loginForm: loginForm,
        basicAuth: basicAuth,
        accessibleWithoutAuth: accessibleWithoutAuth,
        authenticationUndetermined:
            status >= 200 &&
            status < 300 &&
            !basicAuth &&
            !loginForm &&
            !accessibleWithoutAuth,
        cracked: cracked,
        crackedUser: crackedUser,
        crackedMethod: crackedMethod,
        credentialAttempts: attempts,
        bruteForceUnsupported: bruteForceUnsupported,
      );
    } catch (_) {
      // Puerto cerrado, timeout o TLS no soportado: si ningún puerto responde,
      // el resultado lo informa como "sin panel detectado".
      return null;
    } finally {
      client.close(force: true);
    }
  }

  List<(String, String, String)> _candidates(
    String? vendor,
    List<String> dictionary,
    int maxAttempts,
  ) {
    // El diccionario elegido por el usuario va primero; el interno queda como
    // respaldo para que los topes bajos no lo dejen sin probar.
    final passwords = _passwords(dictionary);
    final out = <(String, String, String)>[];
    final seen = <String>{};
    void add(String user, String password, String method) {
      if (out.length >= maxAttempts) return;
      if (!seen.add('$user\u0000$password')) return;
      out.add((user, password, method));
    }

    final vendorPairs = _vendorPairs(vendor);
    for (final (user, password) in vendorPairs) {
      add(user, password, 'credenciales por defecto del fabricante');
    }
    for (final password in passwords) {
      for (final user in _commonUsers) {
        add(user, password, 'diccionario común');
      }
    }
    return out;
  }

  /// Candidatos para el navegador (paneles SPA / sólo contraseña).
  ///
  /// El script WebDriver ignora el usuario cuando no hay campo de usuario, así
  /// que aquí cada contraseña se prueba una sola vez para cubrir más
  /// contraseñas dentro del tope.
  List<(String, String, String)> _browserCandidates(
    String? vendor,
    List<String> dictionary,
    int maxAttempts,
  ) {
    final out = <(String, String, String)>[];
    final seen = <String>{};
    void add(String user, String password, String method) {
      if (out.length >= maxAttempts) return;
      if (!seen.add('$user\u0000$password')) return;
      out.add((user, password, method));
    }

    for (final (user, password) in _vendorPairs(vendor)) {
      add(user, password, 'credenciales por defecto del fabricante');
    }
    for (final password in _passwords(dictionary)) {
      add('admin', password, 'diccionario común');
    }
    return out;
  }

  static List<(String, String)> _vendorPairs(String? vendor) => vendor == null
      ? const <(String, String)>[]
      : (_vendorDefaults[vendor] ?? const <(String, String)>[]);

  static List<String> _passwords(List<String> dictionary) {
    final passwords = <String>[];
    final seen = <String>{};
    for (final password in [...dictionary, ..._dictionary]) {
      if (seen.add(password)) passwords.add(password);
    }
    return passwords;
  }

  Future<(String?, String?, int)> _tryBrowser(
    String url,
    List<(String, String, String)> candidates,
    DateTime deadline,
  ) async {
    final browser = _browser;
    if (browser == null) return (null, null, 0);
    final session = await browser.open();
    if (session == null) return (null, null, 0);
    var attempts = 0;
    try {
      for (final (user, password, method) in candidates) {
        if (DateTime.now().isAfter(deadline)) break;
        attempts++;
        final ok = await session.login(
          url: url,
          user: user,
          password: password,
        );
        if (ok) return (user, method, attempts);
      }
    } catch (_) {
      // La sesión se cierra igual.
    } finally {
      await session.close();
    }
    return (null, null, attempts);
  }

  Future<(String?, String?, int)> _tryBasic(
    HttpClient client,
    Uri uri,
    List<(String, String, String)> candidates,
    Duration attemptDelay,
    DateTime deadline,
  ) async {
    var attempts = 0;
    for (final (user, password, method) in candidates) {
      if (DateTime.now().isAfter(deadline)) break;
      if (attempts > 0) await Future<void>.delayed(attemptDelay);
      attempts++;
      try {
        final request = await client.getUrl(uri).timeout(timeout);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
        request.headers.set(HttpHeaders.refererHeader, uri.toString());
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Basic ${base64Encode(utf8.encode('$user:$password'))}',
        );
        final response = await request.close().timeout(timeout);
        final status = response.statusCode;
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>().timeout(timeout);
        final loginRedirect =
            location?.toLowerCase().contains('login') ?? false;
        final success =
            (status >= 200 && status < 300) ||
            (status >= 300 && status < 400 && !loginRedirect);
        if (success) return (user, method, attempts);
      } catch (_) {
        return (null, null, attempts);
      }
    }
    return (null, null, attempts);
  }

  Future<(String?, String?, int)> _tryForm(
    HttpClient client,
    _LoginForm form,
    Map<String, String> cookies,
    List<(String, String, String)> candidates,
    Duration attemptDelay,
    DateTime deadline,
  ) async {
    var attempts = 0;
    for (final (user, password, method) in candidates) {
      if (DateTime.now().isAfter(deadline)) break;
      if (attempts > 0) await Future<void>.delayed(attemptDelay);
      attempts++;
      try {
        final fields = <String, String>{
          ...form.hidden,
          form.userField: user,
          form.passField: password,
        };
        final body = Uri(queryParameters: fields).query;
        final request = form.method == 'get'
            ? await client
                  .getUrl(form.uri.replace(query: body))
                  .timeout(timeout)
            : await client.postUrl(form.uri).timeout(timeout);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
        request.headers.set(HttpHeaders.refererHeader, form.uri.toString());
        if (cookies.isNotEmpty) {
          request.headers.set(
            HttpHeaders.cookieHeader,
            [for (final entry in cookies.entries) '${entry.key}=${entry.value}']
                .join('; '),
          );
        }
        if (form.method != 'get') {
          request.headers.contentType = ContentType(
            'application',
            'x-www-form-urlencoded',
            charset: 'utf-8',
          );
          request.write(body);
        }
        final response = await request.close().timeout(timeout);
        final responseBody = await _readBody(response).timeout(timeout);
        _absorbCookies(response.headers, cookies);
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (_isFormSuccess(response.statusCode, responseBody, location)) {
          return (user, method, attempts);
        }
      } catch (_) {
        return (null, null, attempts);
      }
    }
    return (null, null, attempts);
  }

  Future<String> _readBody(HttpClientResponse response) async {
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
      if (bytes.length >= _maxBodyBytes) break;
    }
    final clipped = bytes.length > _maxBodyBytes
        ? bytes.sublist(0, _maxBodyBytes)
        : bytes;
    return utf8.decode(clipped, allowMalformed: true);
  }

  static void _absorbCookies(HttpHeaders headers, Map<String, String> jar) {
    headers.forEach((name, values) {
      if (name.toLowerCase() != HttpHeaders.setCookieHeader) return;
      for (final value in values) {
        final pair = value.split(';').first.trim();
        final equals = pair.indexOf('=');
        if (equals <= 0) continue;
        jar[pair.substring(0, equals).trim()] = pair
            .substring(equals + 1)
            .trim();
      }
    });
  }

  static _LoginForm? _extractLoginForm(String body, Uri base) {
    final formPattern = RegExp(
      r'<form\b([^>]*)>(.*?)</form>',
      caseSensitive: false,
      dotAll: true,
    );
    for (final formMatch in formPattern.allMatches(body)) {
      final attrs = _attributes(formMatch.group(1)!);
      final inputs = RegExp(
        r'<input\b([^>]*)>',
        caseSensitive: false,
      ).allMatches(formMatch.group(2)!);
      final hidden = <String, String>{};
      String? userField;
      String? passField;
      String? firstText;
      for (final input in inputs) {
        final inputAttrs = _attributes(input.group(1)!);
        final name = inputAttrs['name']?.trim();
        if (name == null || name.isEmpty) continue;
        final type = (inputAttrs['type'] ?? 'text').toLowerCase();
        final value = inputAttrs['value'] ?? '';
        if (type == 'password') passField = name;
        if (type == 'hidden') hidden[name] = value;
        if (type == 'text' || type == 'email') {
          firstText ??= name;
          if (userField == null &&
              RegExp(
                r'user|login|email|account|name',
                caseSensitive: false,
              ).hasMatch(name)) {
            userField = name;
          }
        }
      }
      if (passField == null) continue;
      userField ??= firstText;
      if (userField == null) continue;
      final action = attrs['action']?.trim() ?? '';
      final uri = action.isEmpty ? base : base.resolve(action);
      final method = (attrs['method'] ?? 'post').toLowerCase();
      return _LoginForm(
        uri: uri,
        method: method,
        userField: userField,
        passField: passField,
        hidden: hidden,
      );
    }
    return null;
  }

  static Map<String, String> _attributes(String raw) {
    final result = <String, String>{};
    for (final match in RegExp(
      r'''([\w:-]+)\s*=\s*["']([^"']*)["']''',
    ).allMatches(raw)) {
      result[match.group(1)!.toLowerCase()] = match.group(2)!;
    }
    return result;
  }

  static bool _isFormSuccess(int status, String body, String? location) {
    if (status >= 300 && status < 400) {
      final target = location?.toLowerCase() ?? '';
      return target.isNotEmpty &&
          !target.contains('login') &&
          !target.contains('signin');
    }
    if (status < 200 || status >= 300) return false;
    return !_looksLikeLogin(body) && _looksLikeAdminPage(body);
  }

  static String? _detectVendor(
    String body,
    HttpClientResponse response,
    String? title,
  ) {
    final server = response.headers.value(HttpHeaders.serverHeader) ?? '';
    final text =
        '$server ${title ?? ''} '
                '${body.length > 8192 ? body.substring(0, 8192) : body}'
            .toLowerCase();
    if (text.contains('tp-link') ||
        text.contains('tplink') ||
        text.contains('tpencrypt') ||
        text.contains('archer')) {
      return 'TP-Link';
    }
    if (text.contains('d-link') ||
        text.contains('dlink') ||
        text.contains('dir-')) {
      return 'D-Link';
    }
    if (text.contains('netgear')) return 'Netgear';
    if (text.contains('huawei') ||
        text.contains('echolife') ||
        text.contains('hg8245')) {
      return 'Huawei';
    }
    if (text.contains('zte') || text.contains('zxhn')) return 'ZTE';
    if (text.contains('mikrotik') || text.contains('routeros')) {
      return 'MikroTik';
    }
    if (text.contains('ubiquiti') ||
        text.contains('unifi') ||
        text.contains('ubnt')) {
      return 'Ubiquiti';
    }
    if (text.contains('asus')) return 'Asus';
    if (text.contains('linksys')) return 'Linksys';
    if (text.contains('tenda')) return 'Tenda';
    return null;
  }

  static bool _looksLikeLoginShell(String body) {
    final lower = body.toLowerCase();
    return lower.contains('frame1.js') ||
        lower.contains('tpencrypt') ||
        lower.contains('main-container') ||
        lower.contains('app.init') ||
        lower.contains('opening...');
  }

  static bool _looksLikeAdminPage(String body) {
    final lower = body.toLowerCase();
    return lower.contains('logout') ||
        lower.contains('sign out') ||
        lower.contains('dashboard') ||
        lower.contains('administration');
  }

  static bool _looksLikeLogin(String body) {
    final lower = body.toLowerCase();
    final passwordInput = RegExp(
      r'<input[^>]+type\s*=\s*["'
      ']?password',
      caseSensitive: false,
    ).hasMatch(body);
    return passwordInput ||
        (lower.contains('<form') &&
            lower.contains('password') &&
            (lower.contains('login') || lower.contains('sign in')));
  }

  static String? _title(String body) {
    final match = RegExp(
      r'<title[^>]*>(.*?)</title>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(body);
    final value = match?.group(1)?.trim();
    if (value == null || value.isEmpty) return null;
    return value.length > 80 ? value.substring(0, 80) : value;
  }
}

final class _LoginForm {
  const _LoginForm({
    required this.uri,
    required this.method,
    required this.userField,
    required this.passField,
    required this.hidden,
  });

  final Uri uri;
  final String method;
  final String userField;
  final String passField;
  final Map<String, String> hidden;
}
