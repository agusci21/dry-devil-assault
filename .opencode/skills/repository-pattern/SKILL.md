---
name: repository-pattern
description: "Repositorios: query → result (Result T), abstracción + impl, Hive como persistencia. Carga al crear o revisar acceso a datos."
license: AGPL-3.0
---

# Repositorios (query → result)

## Cuándo cargar

Al crear o revisar un repositorio, sus queries, o el acceso a Hive/archivos.

## Reglas duras

- Un repositorio expone un contrato `IXxxRepository` (abstracto) y un impl
  `XxxRepository`. El contrato vive en `domain` (aquí: `repositories/` del
  módulo) y el impl mapea DTO → entidad en el límite de datos.
- **Toda lectura recibe un `query` y devuelve un `Result<T>`**:

  ```dart
  Future<Result<SystemInfo>> getSystemInfo(GetSystemInfoQuery query);
  ```

- Queries reutilizables en `core/query/query.dart`: `FindAllQuery<T>`,
  `FindOneQuery<T>`, `ExistByQuery<T>`, `SaveCommand<T>`, `DeleteCommand<T>`.
  Para lecturas singulares sin filtro, define un query marcador vacío
  (`GetSystemInfoQuery`).
- **Persistencia = Hive** (NoSQL). Si la feature persiste, abre su **caja**
  dentro del repositorio (nunca en la UI) y documenta el **modelo de datos** en
  `docs/features/<feature>/data-model.md`. Hive no es relacional: piensa en
  cajas y documentos, no en tablas.
- El impl captura fallos de infraestructura y los convierte en `AppError`
  (`CouldNotExecute`), devolviendo `Failure`. No lanza excepciones para
  branching.
- No filtres datos en memoria si la consulta puede expresarse en el query; en
  Hive, usa el predicado `where` del query sobre los valores de la caja.
- Inyecta las integraciones (fuente de datos, Hive) por su abstracción para
  poder testear con fakes.

## Verificación

Testea el repositorio con un fake de la integración: mapeo correcto (crudo →
entidad), valores nulos y el camino de error (integración que lanza).

Devuelve: `ownership`, `query`, `result`, `límite_persistencia` y `next_action`.
