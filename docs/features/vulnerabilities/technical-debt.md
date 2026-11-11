<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Vulnerabilidades — deuda técnica

Este documento registra el estado del instalador del Home y lo que sigue
fuera de la integración **Nmap → Vulnerabilidades**. No es una lista de deseos:
son brechas conocidas del producto con el alcance y los archivos que habría que
tocar.

## 1. Instalador del Home

**Estado:** implementado.

El Home detecta y descarga **Nuclei, Naabu, Nikto, Wapiti y SearchSploit**
desde la sección **Herramientas de auditoría**. La arquitectura se resuelve en
runtime (`amd64`, `arm64`, `armv7`), Naabu recibe capabilities, Nuclei actualiza
templates y SearchSploit se enlaza desde `/opt/exploitdb`.

Implementación:

- `lib/modules/software/entities/audit_tool.dart`
- `lib/integrations/audit_tools/audit_tool_installer.dart`
- `lib/integrations/audit_tools/audit_tool_platform.dart`
- `software_service.dart`, `software_requirements_cubit.dart` y
  `software_requirements_panel.dart`

Pendientes menores:

- Verificar checksums de los binarios descargados cuando el release los publique.
- Mostrar progreso porcentual/tiempo estimado por herramienta; hoy la fila
  activa solo muestra «Descargando…».
- Rollback parcial si una herramienta falla después de instalar otras.
- Añadir un script de provisión no interactivo para instalaciones headless.
- Integrar SearchSploit en el catálogo de exploits; hoy solo se instala y se
  detecta desde el Home.
- Validar los binarios armv7 en un Pi Zero 2 W con Raspberry Pi OS de 32 bits;
  Naabu usa el build musl y no se garantiza en armv6 antiguos.
- OpenVAS, ZAP y RouterSploit siguen siendo instalación manual.

## 2. Camino remoto SDUI/API

**Estado:** diferido a fase 2 por decisión del operador.

- La pantalla remota de `vulnerabilities` sigue siendo un
  `PlaceholderUiScreen`.
- La pantalla remota de Nmap muestra un resumen del reporte, no la lista de
  hosts; por eso todavía no existe una acción remota “Auditar vulnerabilidades”.
- Falta una operación de control API equivalente a `NmapScanOperation` para
  iniciar/consultar una auditoría de un host.

Alcance pendiente:

- Implementar `VulnerabilitiesUiScreen` o, como mínimo, una operación de
  control API que reciba host/perfil/puertos.
- Exponer los hosts del reporte Nmap en SDUI y agregar la acción de auditoría.
- Cubrir el flujo con los revisores `headless-reviewer` y `sdui-reviewer` antes
  de cerrar la deuda.

## 3. IPv6 y hostnames

**Estado:** limitación conocida.

`VulnTarget` solo representa IPv4. El botón **Auditar vulnerabilidades** se
muestra, pero si el host de Nmap no tiene IPv4 se informa que la acción no está
disponible. Los hostnames se usan solo como etiqueta de origen; el objetivo
sigue siendo la IPv4.

Pendiente:

- Extender `VulnTarget` y los comandos para IPv6.
- Decidir si un hostname debe resolverse o pasarse como `--vhost` a Nuclei y
  Nikto.
- Añadir pruebas de seed y comandos para ambos casos.

## 4. Puertos UDP y servicios no TCP

**Estado:** limitación conocida.

El seed conserva solo puertos TCP abiertos. Los puertos UDP que Nmap haya
descubierto no se pasan al plan de vulnerabilidades. Tampoco se conserva el
protocolo por puerto dentro de `VulnScanContext`.

Pendiente:

- Modelar `VulnPort(port, protocol)` en lugar de `List<int>`.
- Construir `-sU` y listas `T:…,U:…` cuando corresponda.
- Ajustar el sondeo web para no probar HTTP sobre UDP.

## 5. Cobertura autenticada y OpenVAS

**Estado:** fuera de alcance.

- No hay soporte de credenciales para escaneos autenticados.
- OpenVAS se puede elegir como perfil, pero no se instala ni configura desde la
  app; sigue dependiendo de GVM/Greenbone y del bridge existente.
- El perfil profundo no incluye OpenVAS por defecto para no convertir una
  auditoría de host en una corrida de hasta 60 minutos.

## 6. Límites operativos en la Pi Zero 2 W

- Nuclei con todas las severidades y Wapiti pueden tardar varios minutos. El
  perfil **Rápido** queda disponible para una primera pasada.
- El perfil profundo aplica `-rate-limit 150` y `-bulk-size 25` a Nuclei, pero
  conviene medir el consumo real con templates actualizadas.
- La actualización de templates de Nuclei no se hace automáticamente en cada
  escaneo; se hace al instalar o manualmente.

## 7. Persistencia del seed

El `VulnScanSeed` **no se persiste**: solo vive en el estado del cubit mientras
el operador está en la feature. Si sale de Vulnerabilidades y vuelve a entrar,
el panel arranca sin el contexto de Nmap. Los hallazgos de la corrida sí quedan
en `vulnerability_scans` al terminar.

Pendiente si el producto lo necesita:

- Guardar el origen (`nmap`, hostname, puertos) en `VulnScanRecord` con una
  migración tolerante de `schemaVersion`.
- Mostrar el origen en el historial de auditorías.
