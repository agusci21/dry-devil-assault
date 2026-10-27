import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/debug_http/services/debug_http/debug_page_builder.dart';

void main() {
  group('escapeHtml', () {
    test('escapes the five significant characters', () {
      expect(escapeHtml("& < > \" '"), '&amp; &lt; &gt; &quot; &#39;');
    });

    test('leaves plain text untouched', () {
      expect(
        escapeHtml('Dry Devil depuración 100 %'),
        'Dry Devil depuración 100 %',
      );
    });

    test('escapes ampersands before the other entities', () {
      expect(escapeHtml('&lt;'), '&amp;lt;');
    });

    test('a malicious message keeps no executable script tag', () {
      final escaped = escapeHtml('<script>alert(1)</script>');

      expect(escaped, isNot(contains('<script>')));
      expect(escaped, contains('&lt;script&gt;'));
      expect(escaped, contains('&lt;/script&gt;'));
    });
  });

  group('buildDebugPage', () {
    test('returns a complete, self-contained HTML5 page', () {
      final html = buildDebugPage();

      expect(html, startsWith('<!DOCTYPE html>'));
      expect(html, contains('charset="utf-8"'));
      expect(html, contains('Dry Devil · Depuración'));
      expect(html, contains("EventSource('/debug/events')"));
      expect(html, contains('JSON.parse'));
      expect(html, contains('textContent'));
      expect(html, contains('createTextNode'));
      expect(html, contains('Pausar auto-scroll'));
      expect(html, contains('Conectado'));
      expect(html, contains('Reconectando'));
      expect(html, contains('500 entradas'));
      expect(html, contains('4 clientes'));
      expect(html, contains('window.location.host'));
    });

    test('has no external assets or unsafe HTML sinks', () {
      final html = buildDebugPage();

      expect(html, isNot(contains('innerHTML')));
      expect(html, isNot(contains('http://')));
      expect(html, isNot(contains('https://')));
      expect(html, isNot(contains('<script src=')));
      expect(html, isNot(contains('<link ')));
    });

    test('is deterministic', () {
      expect(buildDebugPage(), buildDebugPage());
      expect(
        buildDebugPage(maxBacklog: 32, maxClients: 2),
        buildDebugPage(maxBacklog: 32, maxClients: 2),
      );
    });

    test('reflects custom backlog and client limits', () {
      final html = buildDebugPage(maxBacklog: 123, maxClients: 9);

      expect(html, contains('123 entradas'));
      expect(html, contains('9 clientes'));
      expect(html, isNot(contains('500 entradas')));
      expect(html, isNot(contains('4 clientes')));
    });
  });
}
