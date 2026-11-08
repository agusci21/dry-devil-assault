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
   mostrando componente ⇄ cubit ⇄ servicio ⇄ repositorio ⇄ integración, estados
   y ramas de error. Incluye la interacción de usuario (botones/D-pad).
2. **Si persiste datos**: añade una caja Hive y un **diagrama de modelo de datos**
   en `docs/features/<feature>/data-model.md`. Sin diagrama no se toca Hive.
3. **Scaffolding** bajo `lib/modules/<feature>/`:
   - `components/<componente>/cubit/` (cubit + state)
   - `components/<componente>/<componente>.dart`
   - `services/<dominio>/` (i_*.dart + impl + `input_output/<op>/`)
   - `repositories/<dominio>/` (i_*.dart + impl + `query/`)
   - `entities/` si hay entidades propias.
4. **DI**: registra en `infrastructure/ioc_manager.dart`.
5. **Routing**: si la feature es una pantalla propia, añade la entrada en
   `modules/shell/entities/feature_option.dart` y enrútala en
   `modules/shell/components/app_shell/app_shell.dart` (`_contentFor`). Si es
   una sección de ajustes (p. ej. control remoto), intégrala en
   `modules/settings/components/settings_panel/settings_panel.dart` **sin**
   crear una opción de sidebar.
6. **Tests**: solo si el operador los pide. Por defecto, primero se verifica que
   la feature funcione (portátil o equipo real).

## Checklist de entrega

- [ ] La feature funciona en el portátil (cualquier Linux) y, si aplica, en el
      LCD 480x320.
- [ ] `flutter analyze` limpio.
- [ ] Diagrama de flujo y (si aplica) modelo de datos actualizados.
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
