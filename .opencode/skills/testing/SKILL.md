---
name: testing
description: "Unit, widget y e2e con cobertura 100% (gate duro). Carga al escribir o revisar tests."
license: AGPL-3.0
---

# Testing (unit / widget / e2e, 100 %)

## Cuándo cargar

Al escribir o revisar cualquier test, o al intentar subir cobertura.

## Reglas duras

- **Cobertura 100 % con gate duro.** El CI ejecuta
  `flutter test --coverage && ./scripts/check_coverage.sh` y falla por debajo
  de 100 %.
- Tres niveles:
  - **Unit** (`test/`): cubits (fake del servicio), servicios (fake del
    repositorio), repositorios (fake de la integración), formatters, errores,
    query/result, injector. Sin red ni procesos reales.
  - **Widget** (`test/`): cada widget `Dd*` y cada componente, con fakes.
  - **e2e** (`integration_test/`): arranque real (`main()`) y flujos completos.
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
