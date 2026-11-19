---
name: testing
description: "Unit, widget y e2e bajo demanda. Por defecto no se agregan tests: primero la feature debe funcionar. Carga solo si el operador pide tests o el gate."
license: AGPL-3.0
---

# Testing (unit / widget / e2e, bajo demanda)

## Cuándo cargar

Solo cuando el operador pida tests explícitamente, o cuando un test existente
falle por un cambio intencional.

## Reglas duras

- **Por defecto NO se agregan tests.** Primero se implementa y se comprueba que
  la feature funcione (en el portátil o en el equipo real). Los tests se
  agregan después, si el operador los pide; no son un requisito para cerrar una
  feature.
- **La cobertura 100 % es opcional**, no un gate por defecto. No bloquees una
  feature por cobertura ni escribas tests de relleno.
- Si un test existente falla por un cambio intencional, actualizalo con el
  cambio mínimo; no borres ni relajes aserciones para "hacer pasar".
- Tres niveles (cuando se pidan):
  - **Unit** (`test/`): **caso de uso** con fakes de servicios/repositorios (sin
    Flutter ni procesos reales), **cubit** con fake del caso de uso, servicios
    con fake del repositorio, repositorios con fake de la integración,
    formatters, errores, query/result, injector. Sin red ni procesos reales.
  - **Widget** (`test/`): cada widget `Dd*` y cada componente, con fakes.
  - **e2e** (`integration_test/`): arranque real (`main()`) y flujos completos.
- El caso de uso cubre camino feliz, `XxxFailed` por `AppError` relevante,
  cancelación y timeout; el cubit solo se prueba con un fake del caso de uso.
  No testees dos veces la misma regla de negocio.
- Fakes a mano (clases pequeñas) o `Injector()` limpio. No dependas de red.
- En widget tests, usa un viewport kiosk con `setViewport(tester, Size(1024, 768))`
  (el helper de `test/test_helpers.dart`) para evitar overflows del font Ahem.
- Estados con `Equatable`: testea la igualdad (`equals`, `hashCode`) y `props`.
- Errores `const` no se cubren por evaluación en tiempo de compilación:
  instancia los errores **no-const** al menos una vez en los tests de errores.
- Cubits: verifica estado inicial, `Loading`→`Loaded` y `Loading`→`Failed`.
  No uses `stream.listen` para observar estados (entrega asíncrona); usa
  `cubit.state` tras `await`.

## Flujo

1. Escribe el test de la capa más interna hacia fuera.
2. `flutter test --coverage` y revisa los huecos.
3. No uses `// coverage:ignore-line` salvo justificación aprobada.

Devuelve: `niveles_cubiertos`, `huecos`, `comandos` y `next_action`.

## Iteración pre-aprobación

- Mientras la feature esté en revisión, **no corras la suite completa** ni
  escribas tests de cada iteración: usá `flutter analyze lib` y prueba manual.
- Los tests y la cobertura 100 % se escriben cuando el usuario acepta el
  comportamiento y el alcance queda congelado.
- Si un test existente falla por un cambio de diseño aún no aprobado, no lo
  parchees todavía: anotalo y resolvelo en el paso de tests.
