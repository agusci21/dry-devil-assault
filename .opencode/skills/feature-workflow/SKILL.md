---
name: feature-workflow
description: "Proceso completo para añadir una feature: diagrama de flujo, modelo de datos (si persiste), scaffolding, DI, tests y routing."
license: AGPL-3.0
---

# Workflow de feature

## Cuándo cargar

Al implementar una feature nueva de principio a fin. Cargá primero
[`product-vision`](../product-vision/SKILL.md) y
[`architecture`](../architecture/SKILL.md).

## Proceso obligatorio

1. **Diagrama de flujo** en `docs/features/<feature>/flow.md` (Mermaid),
   mostrando componente ⇄ cubit ⇄ **caso de uso** ⇄ servicio ⇄ repositorio ⇄
   integración, estados y ramas de error. Incluye la interacción de usuario
   (botones/D-pad) y la rama `IControlOperation → mismo caso de uso`. Contrato:
   [`docs/domain/use-cases.md`](../../../docs/domain/use-cases.md).
2. **Si persiste datos**: añade una caja Hive y un **diagrama de modelo de datos**
   en `docs/features/<feature>/data-model.md`. Sin diagrama no se toca Hive.
3. **Casos de uso ANTES de la UI** en
   `lib/modules/<feature>/domain/usecases/<nombre>/`: interfaz
   `I<Nombre>UseCase`, impl `<Nombre>UseCase` y `input_output/<nombre>/` con
   `<Nombre>Input`/`<Nombre>Output` (`Success`/`Failed(AppError)`). Ahí vive la
   intención del operador: secuencia, retry, timeout, cancelación y selección de
   herramienta. La UI se escribe después y el cubit solo invoca y mapea.
4. **Scaffolding** bajo `lib/modules/<feature>/`:
   - `domain/usecases/<nombre>/` (caso de uso + input/output)
   - `components/<componente>/cubit/` (cubit + state)
   - `components/<componente>/<componente>.dart`
   - `services/<dominio>/` (i_*.dart + impl + `input_output/<op>/`)
   - `repositories/<dominio>/` (i_*.dart + impl + `query/`)
   - `entities/` si hay entidades propias.
5. **DI**: registra el caso de uso en `infrastructure/ioc_manager.dart` (app con
   Flutter) y en `infrastructure/remote_ui_composition.dart` (daemon sin
   Flutter). El cubit lo recibe por constructor.
6. **Control API**: expón la feature con una `IControlOperation` que llame al
   mismo caso de uso y actualiza el catálogo. Si queda para después, anotala como
   deuda de paridad con ID en `docs/domain/presentation.md` §6. Verificación:
   [`docs/domain/use-cases.md`](../../../docs/domain/use-cases.md) §10.
7. **Routing**: si la feature es una pantalla propia, añade la entrada en
   `modules/shell/entities/feature_option.dart` y enrútala en
   `modules/shell/components/app_shell/app_shell.dart` (`_contentFor`). Si es
   una sección de ajustes (p. ej. control remoto), intégrala en
   `modules/settings/components/settings_panel/settings_panel.dart` **sin**
   crear una opción de sidebar.
8. **Tests**: solo si el operador los pide. Por defecto, primero se verifica que
   la feature funcione (portátil o equipo real).

**Sin UI, siempre:** la feature no está terminada hasta que se puede ejecutar sin
Flutter. El engine (daemon `dry_devil_control` + dominio) conserva el 100 % de la
capacidad aunque la UI no esté montada; una acción que solo existe en el widget es
deuda de paridad, no una excepción.

## Checklist de entrega

- [ ] La feature funciona en el portátil (cualquier Linux) y, si aplica, en el
      LCD 480x320.
- [ ] `flutter analyze` limpio.
- [ ] Diagrama de flujo y (si aplica) modelo de datos actualizados.
- [ ] Existe `domain/usecases/<nombre>/` y el cubit solo invoca y mapea
      `Output → State`; no construye argv, no parsea ni hace retry.
- [ ] Caso de uso registrado en `ioc_manager.dart` y en
      `remote_ui_composition.dart`.
- [ ] Ejecutable sin UI por la control API, o deuda de paridad con ID `P<n>` en
      `docs/domain/presentation.md` §6.
- [ ] Cada acción nueva de UI o de pantalla SDUI tiene operación en el catálogo
      (`catalog`) en el mismo paso, o deuda con ID.
- [ ] Paridad **verificada ejecutando**, no solo afirmada: compilá
      `dart compile exe tool/control/main.dart` (o usá el daemon instalado),
      levantá `dry_devil_control` y ejecutá la operación por el protocolo NDJSON
      sobre TCP `127.0.0.1:8765`.
- [ ] Dependencias registradas y feature enrutada (sidebar o Ajustes).
- [ ] Scroll con controles (`DdScrollArea`); navegación con D-pad/botones; botones grandes.
- [ ] Tests: solo si se pidieron.

## Dudas

Si hay ambigüedad en el alcance, el contrato de datos, los permisos o el modelo
de persistencia, **consulta al usuario** antes de implementar.

Devuelve: `feature`, `diagramas`, `archivos`, `tests`, `riesgos` y `next_action`.

## Iteración rápida antes de los tests (ahorro de tokens)

Mientras el usuario no haya aceptado la feature, el objetivo es **iterar rápido
y barato**, no cerrar el gate:

1. Hacé cambios quirúrgicos y reutilizá rutas, firmas y patrones ya explorados;
   no vuelvas a leer el repo completo en cada iteración.
2. Verificá sólo con `flutter analyze lib` (o el archivo tocado) y prueba manual.
   **No escribas ni corras la suite completa** en cada vuelta.
3. Si el usuario revierte o pide otra pantalla, no rehagas lo aceptado: agregá
   pantallas/entradas nuevas y limitá el cambio a la navegación o conexión.
4. No escribas tests durante la iteración. Si el operador los pide, agregalos
   con la feature ya congelada.
5. `./scripts/check_full.sh` es opcional: ejecutalo solo si el operador lo pide.

Esto evita quemar contexto/tokens en tests de un diseño que todavía puede
cambiar.
