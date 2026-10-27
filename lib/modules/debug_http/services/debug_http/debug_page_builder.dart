// Builds the self-contained HTML console served at `GET /debug`.
//
// The page has no external assets, fonts or CDN links: CSS and JavaScript are
// inlined so the Pi can answer without touching the filesystem. Server data is
// always rendered with `textContent`, never as HTML.

/// Escapes the five HTML-significant characters, `&` first so the entities
/// produced by the other replacements are not escaped again.
String escapeHtml(String value) {
  return value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}

/// Returns the complete `/debug` page.
///
/// [maxBacklog] and [maxClients] are only shown in the limits note; the actual
/// buffer and client caps are enforced by the HTTP service.
String buildDebugPage({int maxBacklog = 500, int maxClients = 4}) {
  return '''<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Dry Devil · Depuración</title>
<style>
:root {
  color-scheme: dark;
  --bg: #101418;
  --panel: #171d23;
  --border: #2a3540;
  --text: #d7e0e8;
  --muted: #8b9aa8;
  --accent: #4cc2ff;
  --ok: #56d364;
  --warn: #f0b429;
}
* { box-sizing: border-box; }
html, body { margin: 0; padding: 0; }
body {
  min-height: 100vh;
  background: var(--bg);
  color: var(--text);
  font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
  font-size: 16px;
  line-height: 1.45;
}
header {
  padding: 16px 18px 8px;
  border-bottom: 1px solid var(--border);
}
h1 { margin: 0; font-size: 1.35rem; letter-spacing: .2px; }
.meta { margin: 4px 0 0; color: var(--muted); font-size: .9rem; }
main { padding: 14px 18px 40px; }
.bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 10px 16px;
  margin-bottom: 8px;
}
.status {
  font-weight: 600;
  padding: 2px 10px;
  border: 1px solid var(--border);
  border-radius: 999px;
}
.status-on { color: var(--ok); border-color: var(--ok); }
.status-off { color: var(--warn); border-color: var(--warn); }
.counter { color: var(--muted); }
.pause {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  min-height: 44px;
  margin-left: auto;
  cursor: pointer;
}
.pause input { width: 20px; height: 20px; accent-color: var(--accent); }
.limits { margin: 0 0 12px; color: var(--muted); font-size: .85rem; }
.events {
  min-height: 40vh;
  margin: 0;
  padding: 10px 12px;
  background: var(--panel);
  border: 1px solid var(--border);
  border-radius: 10px;
  font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
  font-size: .86rem;
  white-space: pre-wrap;
  overflow-wrap: anywhere;
}
.entry { display: block; padding: 3px 0; border-bottom: 1px solid rgba(255, 255, 255, .04); }
.entry:last-child { border-bottom: 0; }
.ts { color: var(--muted); }
.level { font-weight: 700; text-transform: uppercase; }
.level-debug { color: var(--muted); }
.level-info { color: var(--accent); }
.level-warning { color: var(--warn); }
.level-error { color: #ff6b6b; }
.event-name { color: #c792ea; }
.message { color: var(--text); }
.data { color: var(--muted); }
.empty { color: var(--muted); font-style: italic; }
@media (max-width: 560px) {
  body { font-size: 15px; }
  header, main { padding-left: 12px; padding-right: 12px; }
  .pause { margin-left: 0; }
}
</style>
</head>
<body>
<header>
  <h1>Dry Devil · Depuración</h1>
  <p class="meta">Servidor: <span id="host">—</span></p>
</header>
<main>
  <div class="bar">
    <span id="status" class="status status-off">Conectando…</span>
    <span id="counter" class="counter">0 eventos</span>
    <label class="pause" for="pause">
      <input type="checkbox" id="pause">
      Pausar auto-scroll
    </label>
  </div>
  <p class="limits">Límites en memoria: $maxBacklog entradas · $maxClients clientes simultáneos (al superar el límite se cierra el más antiguo).</p>
  <pre id="events" class="events"><span class="empty">Esperando eventos…</span></pre>
</main>
<script>
(function () {
  'use strict';

  var log = document.getElementById('events');
  var status = document.getElementById('status');
  var counter = document.getElementById('counter');
  var pause = document.getElementById('pause');
  var host = document.getElementById('host');
  var total = 0;
  var waiting = true;
  var source = null;

  if (host) {
    host.textContent = window.location.host || 'local';
  }

  function setStatus(label, online) {
    status.textContent = label;
    status.className = online ? 'status status-on' : 'status status-off';
  }

  function clearPlaceholder() {
    if (waiting) {
      log.textContent = '';
      waiting = false;
    }
  }

  function addSpan(parent, className, value) {
    var span = document.createElement('span');
    span.className = className;
    span.textContent = value;
    parent.appendChild(span);
  }

  function render(entry) {
    if (!entry || typeof entry !== 'object') {
      return;
    }
    clearPlaceholder();
    var row = document.createElement('span');
    row.className = 'entry';
    addSpan(row, 'ts', String(entry.ts || ''));
    row.appendChild(document.createTextNode(' '));
    addSpan(row, 'level level-' + String(entry.level || 'info'), String(entry.level || 'info'));
    row.appendChild(document.createTextNode(' '));
    addSpan(row, 'event-name', String(entry.event || ''));
    row.appendChild(document.createTextNode(' '));
    addSpan(row, 'message', String(entry.message || ''));
    if (entry.data !== undefined && entry.data !== null) {
      row.appendChild(document.createTextNode(' '));
      addSpan(row, 'data', JSON.stringify(entry.data));
    }
    log.appendChild(row);
    total += 1;
    counter.textContent = total + (total === 1 ? ' evento' : ' eventos');
    if (!pause.checked) {
      window.scrollTo(0, document.body.scrollHeight);
    }
  }

  function connect() {
    if (source) {
      source.close();
    }
    setStatus('Reconectando…', false);
    source = new EventSource('/debug/events');
    source.onopen = function () {
      setStatus('Conectado', true);
    };
    source.onerror = function () {
      setStatus('Reconectando…', false);
    };
    source.onmessage = function (message) {
      var entry;
      try {
        entry = JSON.parse(message.data);
      } catch (error) {
        return;
      }
      render(entry);
    };
  }

  connect();
})();
</script>
</body>
</html>
''';
}
