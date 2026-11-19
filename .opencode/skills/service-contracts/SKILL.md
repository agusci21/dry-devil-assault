---
name: service-contracts
description: "Contratos de servicio: input/output tipados (XxxInput, XxxOutput con XxxSuccess/XxxFailed). Carga al crear o revisar un servicio."
license: AGPL-3.0
---

# Contratos de servicio (input → output)

## Cuándo cargar

Al crear o revisar un servicio de aplicación, su input o su output.

## Reglas duras

- Todo caso de uso de servicio recibe un **Input** tipado y devuelve un
  **Output** tipado que representa éxito o fallo de dominio.
- `Output` es una `sealed class XxxOutput` con variantes:

  ```dart
  sealed class GetSystemInfoOutput {}
  final class GetSystemInfoSuccess extends GetSystemInfoOutput {
    const GetSystemInfoSuccess(this.info);
    final SystemInfo info;
  }
  final class GetSystemInfoFailed extends GetSystemInfoOutput {
    const GetSystemInfoFailed(this.error);
    final AppError error;
  }
  ```

- El servicio declara su contrato en una interfaz `IXxxService` y lo implementa
  en `XxxService`. La interfaz y el impl viven en
  `lib/modules/<feature>/services/<dominio>/` con los I/O en
  `input_output/<operación>/`.
- El impl traduce el `Result<T>` del repositorio al `Output` (usa `fold`), sin
  lógica de negocio adicional:

  ```dart
  return result.fold(
    onSuccess: GetSystemInfoSuccess.new,
    onFailure: GetSystemInfoFailed.new,
  );
  ```

- Un servicio puede llamar a **otro servicio** (inyectado) o a un **repositorio**.
  No llama a integraciones directamente.
- La variante `Success` sin campos es una clase vacía (`final class X {}`), sin
  constructor muerto.
- Devuelve **lo mínimo** que el llamador necesita, nunca entidades con secretos
  o datos que el cliente pueda volver a cargar.

## Servicio vs caso de uso

- El **servicio** no decide el flujo ni la secuencia entre operaciones: es una
  operación técnica atómica. El **caso de uso** sí decide: intención del
  operador, orden, retry, timeout, cancelación y selección de herramienta.
- El caso de uso reusa el mismo estilo de I/O (`XxxInput` → `XxxOutput` con
  `XxxSuccess`/`XxxFailed(AppError)`), sin excepciones para control de flujo.
- El **cubit no consume servicios directamente**: invoca el caso de uso y mapea
  su output al estado. Si un cubit necesita un servicio para decidir, esa
  decisión pertenece a un caso de uso.

## Verificación

Testea: éxito, fallo esperado y fallo inesperado del repositorio (fake), sin
asertar detalles de implementación.

Devuelve: `use_case`, `input`, `output`, `fallos` y `next_action`.
