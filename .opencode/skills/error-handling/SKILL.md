---
name: error-handling
description: "Errores normalizados: AppError tipado, Result T y mapeo en el límite. Carga al implementar o revisar caminos de fallo."
license: AGPL-3.0
---

# Manejo de errores (AppError)

## Cuándo cargar

Al implementar o revisar cubits, servicios, repositorios, integraciones o
cualquier camino de fallo.

## Reglas duras

- Los fallos esperados de dominio se representan como **valores tipados**
  (`AppError`), no como excepciones para branching.
- Jerarquía en `core/errors/app_error.dart`:

  | Clase | Significado | `code` |
  |---|---|---|
  | `NotFound` | recurso/entidad no existe | el que se pase |
  | `InvalidOperation` | el estado actual prohíbe la operación | el que se pase |
  | `CouldNotExecute` | comando/integración falló (exit≠0, IO) | el que se pase |
  | `GenericError` | fallo genérico sin detalle | `unexpected_error` |
  | `UnexpectedError` | fallo con detalle (no mostrar al usuario) | `unexpected_error` |

- `code` es estable y legible por máquina (snake_case). `message` es para logs y
  tooling, nunca se muestra cruda al usuario si trae detalle de infraestructura.
- En un repositorio, `catch` → `Failure(CouldNotExecute('…', details: '$error'))`
  para conservar el detalle; no devuelvas `null` ni lances.
- Los servicios traducen `Result` a `XxxFailed(error)`; los cubits traducen a un
  estado `Failed(error)`. Cada 500/camino inesperado tiene **una** forma.
- No filtres secretos, SQL, tokens ni stack traces a la UI.

## Verificación

Testea: fallo esperado, fallo inesperado de la dependencia, y el mapeo de
código en cada capa.

Devuelve: `camino_de_fallo`, `errores`, `mapeos` y `next_action`.
