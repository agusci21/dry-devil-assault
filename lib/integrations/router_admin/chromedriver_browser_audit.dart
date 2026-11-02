import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/router_admin/i_router_browser_audit.dart';

/// WebDriver local con `chromedriver` para logins SPA/JavaScript.
final class ChromedriverBrowserAudit implements IRouterBrowserAudit {
  ChromedriverBrowserAudit({
    required IProcessRunner processRunner,
    this.startupTimeout = const Duration(seconds: 8),
  }) : _processRunner = processRunner;

  final IProcessRunner _processRunner;
  final Duration startupTimeout;

  String? _chromedriver;
  String? _chromium;

  @override
  Future<bool> isAvailable() async {
    _chromedriver = await _which('chromedriver');
    _chromium = await _which('chromium') ?? await _which('chromium-browser');
    return _chromedriver != null && _chromium != null;
  }

  @override
  Future<IRouterBrowserSession?> open() async {
    if (!await isAvailable()) return null;
    final port = await _freePort();
    final driver = _chromedriver!;
    final chromium = _chromium!;
    IProcessHandle? handle;
    try {
      handle = await _processRunner.start(driver, [
        '--port=$port',
        '--allowed-ips=127.0.0.1',
      ]);
      // Consumir salidas para no bloquear el proceso.
      unawaited(handle.stdoutLines.drain<void>());
      unawaited(handle.stderrLines.drain<void>());

      final client = _WebDriverClient(port);
      final ready = await _waitReady(client);
      if (!ready) {
        handle.kill();
        client.close();
        return null;
      }
      final sessionId = await client.createSession(chromiumBinary: chromium);
      if (sessionId == null) {
        handle.kill();
        client.close();
        return null;
      }
      return _WebDriverSession(
        client: client,
        sessionId: sessionId,
        handle: handle,
      );
    } catch (_) {
      handle?.kill();
      return null;
    }
  }

  Future<bool> _waitReady(_WebDriverClient client) async {
    final deadline = DateTime.now().add(startupTimeout);
    while (DateTime.now().isBefore(deadline)) {
      if (await client.status()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return false;
  }

  Future<int> _freePort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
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
}

final class _WebDriverSession implements IRouterBrowserSession {
  _WebDriverSession({
    required _WebDriverClient client,
    required String sessionId,
    required IProcessHandle handle,
  }) : _client = client,
       _sessionId = sessionId,
       _handle = handle;

  final _WebDriverClient _client;
  final String _sessionId;
  final IProcessHandle _handle;

  @override
  Future<bool> login({
    required String url,
    required String user,
    required String password,
  }) async {
    if (!await _client.navigate(_sessionId, url)) return false;
    await Future<void>.delayed(const Duration(milliseconds: 900));
    final filled = await _client.execute(_sessionId, _fillScript, [
      user,
      password,
    ]);
    if (filled != true) return false;
    await Future<void>.delayed(const Duration(milliseconds: 2600));
    final state = await _client.execute(_sessionId, _stateScript, const []);
    if (state is! Map) return false;
    final passwordVisible = state['passwordVisible'] == true;
    final text = '${state['text'] ?? ''}'.toLowerCase();
    return !passwordVisible &&
        (text.contains('logout') ||
            text.contains('cerrar sesi') ||
            text.contains('dashboard') ||
            text.contains('internet') ||
            text.contains('inalámbric') ||
            text.contains('wireless'));
  }

  @override
  Future<void> close() async {
    await _client.deleteSession(_sessionId);
    _handle.kill();
    _client.close();
  }

  static const String _fillScript = r'''
    const visible = (el) => el.offsetParent !== null || el.getClientRects().length > 0;
    const inputs = [...document.querySelectorAll('input')];
    const password = inputs.find((el) => (el.type || '').toLowerCase() === 'password' && visible(el));
    if (!password) return false;
    const user = inputs.find((el) => {
      const type = (el.type || 'text').toLowerCase();
      return (type === 'text' || type === 'email' || type === '') && el !== password && visible(el);
    });
    const set = (el, value) => {
      const desc = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value');
      desc.set.call(el, value);
      el.dispatchEvent(new Event('input', { bubbles: true }));
      el.dispatchEvent(new Event('change', { bubbles: true }));
    };
    if (user) set(user, arguments[0]);
    set(password, arguments[1]);
    const button = [...document.querySelectorAll('button, a, input[type=submit], input[type=button]')]
      .filter(visible)
      .find((el) => /iniciar sesi[oó]n|log ?in|sign in|entrar|conectar/i.test((el.innerText || el.value || '').trim()));
    if (button) button.click();
    else if (password.form && password.form.requestSubmit) password.form.requestSubmit();
    else if (password.form) password.form.submit();
    else password.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', keyCode: 13, bubbles: true }));
    return true;
  ''';

  static const String _stateScript = r'''
    const visible = (el) => el.offsetParent !== null || el.getClientRects().length > 0;
    return {
      passwordVisible: [...document.querySelectorAll('input[type=password]')].some(visible),
      text: (document.body && document.body.innerText || '').slice(0, 2500),
      url: location.href
    };
  ''';
}

final class _WebDriverResponse {
  const _WebDriverResponse(this.ok, this.value);

  final bool ok;
  final Object? value;
}

final class _WebDriverClient {
  _WebDriverClient(this.port)
    : _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);

  final int port;
  final HttpClient _client;

  Uri _uri(String path) => Uri.parse('http://127.0.0.1:$port$path');

  Future<bool> status() async {
    try {
      final request = await _client
          .getUrl(_uri('/status'))
          .timeout(const Duration(seconds: 2));
      final response = await request.close().timeout(
        const Duration(seconds: 2),
      );
      await response.drain<void>();
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<String?> createSession({required String chromiumBinary}) async {
    final response = await _request('POST', '/session', {
      'capabilities': {
        'alwaysMatch': {
          'browserName': 'chrome',
          'goog:chromeOptions': {
            'binary': chromiumBinary,
            'args': [
              '--headless=new',
              '--no-sandbox',
              '--disable-gpu',
              '--disable-dev-shm-usage',
              '--no-first-run',
              '--no-default-browser-check',
            ],
          },
        },
      },
    });
    if (!response.ok) return null;
    final value = response.value;
    if (value is Map) return value['sessionId']?.toString();
    return null;
  }

  Future<bool> navigate(String sessionId, String url) async {
    final response = await _request('POST', '/session/$sessionId/url', {
      'url': url,
    });
    return response.ok;
  }

  Future<Object?> execute(
    String sessionId,
    String script,
    List<Object?> args,
  ) async {
    final response = await _request(
      'POST',
      '/session/$sessionId/execute/sync',
      {'script': script, 'args': args},
    );
    return response.ok ? response.value : null;
  }

  Future<void> deleteSession(String sessionId) async {
    await _request('DELETE', '/session/$sessionId', null);
  }

  Future<_WebDriverResponse> _request(
    String method,
    String path,
    Object? body,
  ) async {
    try {
      final request = await _client
          .openUrl(method, _uri(path))
          .timeout(const Duration(seconds: 10));
      request.headers.contentType = ContentType.json;
      if (body != null) {
        final bytes = utf8.encode(jsonEncode(body));
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final text = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const _WebDriverResponse(false, null);
      }
      if (text.isEmpty) return const _WebDriverResponse(true, null);
      final decoded = jsonDecode(text);
      if (decoded is Map && decoded.containsKey('value')) {
        return _WebDriverResponse(true, decoded['value']);
      }
      return _WebDriverResponse(true, decoded);
    } catch (_) {
      return const _WebDriverResponse(false, null);
    }
  }

  void close() => _client.close(force: true);
}
