---
name: feature-workflow
description: "Proceso completo para añadir una feature: diagrama de flujo, modelo de datos (si persiste), scaffolding, DI, tests y routing."
license: AGPL-3.0
---

# Workflow de feature

## Cuándo cargar

Al implementar una feature nueva de principio a fin.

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
5. **Routing**: añade la entrada en `modules/shell/entities/feature_option.dart`
   y enruta el contenido en `modules/shell/components/app_shell/app_shell.dart`
   (`_contentFor`).
6. **Tests** de cada capa + widget test + (si aplica) e2e. Cobertura 100 %.

## Checklist de entrega

- [ ] `flutter analyze` limpio.
- [ ] `flutter test --coverage` al 100 % (`scripts/check_coverage.sh`).
- [ ] Diagrama de flujo y (si aplica) modelo de datos actualizados.
- [ ] Dependencias registradas y feature enrutada en el shell.
- [ ] Scroll con controles (`DdScrollArea`); navegación con D-pad/botones; botones grandes.

## Dudas

Si hay ambigüedad en el alcance, el contrato de datos, los permisos o el modelo
de persistencia, **consulta al usuario** antes de implementar.

Devuelve: `feature`, `diagramas`, `archivos`, `tests`, `riesgos` y `next_action`.
