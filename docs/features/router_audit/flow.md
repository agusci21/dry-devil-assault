# Auditoría de router (panel de administración)

Módulo independiente, de **sólo lectura**, para auditar el panel de
administración del gateway. El rediseño es **por herramientas**: ya no hay
niveles A–F. Cada herramienta es un paso de una secuencia ordenada de liviana a
pesada, y la app ejecuta sólo lo que el operador elige o, si lo habilita, desde
esa herramienta hacia las más pesadas.

No modifica configuración, no explota CVEs y no envía acciones del router: sólo
detecta el panel, prueba credenciales acotadas y ejecuta herramientas de
auditoría contra el gateway.

> Uso exclusivo en redes propias o ajenas bajo contrato/permiso escrito. El
> acceso no autorizado a equipos ajenos es ilegal.

## Alcance

- Auditoría **de sólo lectura** del gateway privado detectado por el sistema.
  No admite hosts arbitrarios.
- **Autorización obligatoria**: el operador debe marcar la confirmación antes de
  iniciar. Sin autorización, gateway detectado y una herramienta disponible, el
  botón ▶ permanece deshabilitado.
- **Las contraseñas no se muestran, no se guardan y no se registran**, ni en la
  UI, ni en logs, ni en resultados, ni en tests. Sólo se informa el usuario y el
  método que encontró el acceso.
- No automatiza CSRF fuera del formulario, no sigue enlaces de acciones y no
  cambia la configuración del router.

## Flujo

```mermaid
flowchart TD
  U[Operador] -->|abre módulo| P[RouterAuditPanel]
  P --> C[RouterAuditCubit]
  C -->|findGateway| S[RouterAuditService]
  S --> R[RouterAuditRepository]
  R --> G[RouterGatewaySource]
  G -->|ip -4 route| OS[Sistema]
  G -->|gateway privado| C
  U -->|marca autorización| C
  C -->|detecta herramientas| D[RouterToolDetector]
  D -->|disponibilidad por herramienta| C
  U -->|elige herramienta inicial| L[Tarjetas ordenadas liviano→pesado]
  L --> C
  U -->|▶ en el appbar| C
  C -->|¿autorización + gateway + herramienta disponible?| Q[Pasos a ejecutar]
  Q -->|sin auto: sólo la elegida| E[Ejecución secuencial por pasos]
  Q -->|con auto: desde la elegida hacia las más pesadas| E
  E --> T[Tabs y logs por paso]
  T -->|¿acceso? sí| X[Corte: resto Omitido]
  T -->|no y hay siguiente herramienta| E
  T -->|no y no hay siguiente| M[Resultado global por merge]
  X --> M
  M --> V[RouterAuditView]
```

Cada paso tiene su propio estado, su propio log y sus propios hallazgos. Las
herramientas no instaladas o no integradas también ocupan un paso: se muestran
como saltadas y la secuencia continúa.

## Herramientas

Orden de ejecución, de la más liviana a la más pesada:

| # | Herramienta | Motor | Integración | Requisito |
|---:|---|---|---|---|
| 1 | Motor HTTP | HTTP directo | Integrada, built-in | Ninguno |
| 2 | Nmap NSE | Nmap | Integrada | `nmap` instalado |
| 3 | Nuclei | Nuclei | Integrada | `nuclei` instalado |
| 4 | Chromium/WebDriver | Navegador real | Integrada | `chromedriver` + Chromium (`sudo apt install chromium-driver`) |
| 5 | Hydra | Hydra | **No integrada aún** | `hydra` instalado; si falta, tarjeta amarilla; si está, “Integración pendiente” |
| 6 | RouterSploit | RouterSploit | **No integrada aún** | `routersploit` / `rsf.py` |
| 7 | ZAP | ZAP | **No integrada aún** | `zap.sh` / `zap-baseline.py` |
| 8 | OpenVAS/GVM | OpenVAS/GVM | **No integrada aún** | `omp` / `gvm-cli`; OpenVAS es el escáner de GVM, se instala con Greenbone Community Edition (contenedores/repo), no con un `apt install gvm` simple |

Las cuatro primeras son las únicas que Dry Devil puede ejecutar hoy. Las cuatro
restantes se listan para que el operador vea el escalado completo, pero no se
ejecutan.

## Configuración

- **Tarjetas de herramientas ordenadas** de liviana a pesada, cada una con
  nombre, descripción, estado y pista de instalación.
- Si falta el software, la tarjeta va en **amarillo** y muestra el texto exacto
  **`(Requiere instalar software)`** junto con su pista de instalación.
- Si el software está instalado pero la herramienta no está integrada, la
  tarjeta va en **gris** con **“Integración pendiente”**.
- Cualquier herramienta **disponible** (instalada e integrada) se puede elegir
  directamente como punto de partida, sin ejecutar las anteriores.
- Checkbox **“Ejecutar también las herramientas siguientes”** (auto-escalado):
  ejecuta desde la elegida hacia las más pesadas. Sin auto, se ejecuta **sólo**
  la herramienta elegida.
- El selector de diccionario y el aviso de autorización conviven con las
  tarjetas. La acción **▶** vive en el appbar y sólo se habilita con la
  autorización marcada, el gateway detectado y la herramienta elegida
  disponible.

## Pantalla de ejecución

Al iniciar se navega a la vista de ejecución. La configuración deja de ser
editable y el appbar muestra un botón **atrás** para volver, deshabilitado
mientras la secuencia corre.

- **Tabs por herramienta** en el encabezado, con scroll horizontal y botones
  **‹ ›** para recorrerlas. Cada tab muestra el nombre corto de la herramienta y
  un punto de color con su estado; la tab activa se resalta y se mantiene
  visible.
- **Colores por estado**:
  - **Pendiente**: gris.
  - **Ejecutando**: azul.
  - **Acceso encontrado**: verde.
  - **Sin acceso**: ámbar.
  - **Error**: rojo.
  - **No instalada**: amarillo.
  - **Integración pendiente**: gris.
  - **Omitida**: gris atenuado.
- **Consola de logs por paso** con auto-follow (se pausa al subir y se reanuda
  al tocar el botón de seguir), tope de **500 líneas** por paso y tipografía
  **monoespaciada**. Si se recorta, se avisa que la salida se truncó para
  ahorrar memoria.
- **Estado del paso** en el encabezado de la consola: `Escaneando con X…`,
  `Acceso encontrado con X`, `X no logró acceso`, `X falló`,
  `X · Requiere instalar software`, `X · Integración pendiente` y
  `X · Omitida`, con el detalle o el resumen debajo.
- El pie indica el paso activo sobre el total y que las tabs permiten ver otra
  herramienta.

## Comportamiento de la secuencia

- Las herramientas **no instaladas** y las **no integradas** se muestran como
  pasos saltados (`No instalada` / `Integración pendiente`) y no cortan la
  secuencia.
- Si un paso encuentra **acceso** (credencial válida o panel accesible sin
  autenticación), la secuencia **corta** y todas las herramientas restantes
  quedan como **“Omitida”**.
- Los **logs y findings se acumulan por paso**. Cada tab conserva su salida
  aunque se cambie de herramienta.
- El **resultado global** se arma por **merge** de los resultados de los pasos:
  paneles, hallazgos y severidades se deduplican; el detalle por herramienta se
  mantiene visible en su tab.

## Ejecución CLI

- **Nmap NSE**: `-Pn -p 80,8080,443,8443 --script http-default-accounts`, con
  timeouts acotados para no colgar la Pi.
- **Nuclei**: `-u http://<gateway> -tags default-login,router -jsonl -silent`
  con `-nc`, `-timeout 10` y `-retries 0`.
- Ambas se ejecutan con **streaming línea a línea** hacia la consola del paso y
  con **timeout/interrupt** del proceso al vencer.
- Toda línea pasa por **sanitización**: se enmascaran contraseñas y cabeceras de
  autorización con `***` antes de mostrarse o guardarse.
- En Nuclei, los **resultados extraídos** (`extracted-results`) se ocultan; sólo
  se registra un aviso de que existen, sin volcar su contenido.

## Diccionarios

- Se listan y descargan **igual que en hashcat**, desde el mismo directorio de
  wordlists. Presets HTTPS de SecLists: Top 1000, Top 10k y Top 100k. No se
  aceptan URLs arbitrarias.
- El **diccionario seleccionado se prioriza** sobre el fallback interno: sus
  entradas se prueban primero y después el fallback común.
- **HTTP y WebDriver** usan el diccionario seleccionado. En WebDriver se prueba
  **una contraseña por intento con usuario `admin`**, para cubrir paneles
  *password-only* o SPA que no aceptan un campo de usuario.

## Empaquetado

- `chromium` y `chromium-driver` se declaran en **`Suggests`** del `.deb`: son
  opcionales y **no se instalan por defecto en la Pi Zero**. Para habilitar
  WebDriver en un equipo con recursos:
  `sudo apt install chromium-driver` (arrastra Chromium si falta).

## Fuera de alcance

- **Hydra, RouterSploit, ZAP y OpenVAS/GVM** todavía **no están integrados**:
  sólo aparecen como tarjetas informativas y pasos saltados. **Metasploit**
  tampoco está integrado.
- No existen **niveles A–F** ni topes de intentos por nivel. La progresión es
  por herramienta y el corte depende de encontrar acceso.
- No se explotan vulnerabilidades ni se modifican equipos.
