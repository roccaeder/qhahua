# Contratos entre Rails y Python

Rails y el worker de Python solo se hablan por la tabla `pipeline_jobs`: Rails deja un trabajo con un `payload` en JSON y Python lo procesa. Cada tipo de trabajo (`kind`) tiene aquí su contrato en [JSON Schema](https://json-schema.org/) 2020-12.

| Contrato | Lo arma | Lo valida |
| --- | --- | --- |
| [`ingest.schema.json`](ingest.schema.json) (v1) | Rails, al encolar un lote | Python, al tomar el trabajo |
| [`reapply.schema.json`](reapply.schema.json) (v1) | Rails, después de una decisión de la revisión | Python, al tomar el trabajo |
| [`export.schema.json`](export.schema.json) (v1) | Rails, al pedir una descarga a Excel | Python, al tomar el trabajo |

## Quién revisa qué

- **Python valida al recibir** (`qhahua_etl.shared.contracts.validate`, con `jsonschema`). Si el payload no cumple, el trabajo queda `failed` con el campo que falla, antes de empezar a procesar.
- **Rails no valida en cada envío**: el payload lo arma nuestro propio código en un solo lugar. Un test lo comprueba con `assert_matches_contract` (`test/test_helpers/contract_helper.rb`), sin gemas.

## Fixtures

`fixtures/<kind>/valid/` y `fixtures/<kind>/invalid/` los recorren los tests de los dos lados (`test/contracts/` y `pipeline/tests/shared/`), que deben llegar al mismo resultado.

Un fixture inválido se llama `<campo>--<motivo>.json`; el campo es el único que debe fallar. Ejemplo: `file_key--missing.json`.

## Agregar un tipo de trabajo

1. Crea `<kind>.schema.json` con `$id` `https://qhahua.app/contracts/<kind>/v1`, `schema_version` con `const: 1` y `additionalProperties: false`.
2. Agrega fixtures válidos e inválidos en `fixtures/<kind>/`.
3. Agrega el tipo a `KINDS` en los tests de los dos lados (`test/contracts/contracts_test.rb` y `pipeline/tests/shared/test_contracts.py`).

`assert_matches_contract` entiende solo `type` (`integer`, `string`), `const`, `minimum` y `minLength`. Si usas otra regla, el ayudante falla y avisa: agrégala allí primero.

## Cambiar un contrato

- **Compatible** (agregar un campo opcional): edita el esquema y sus fixtures.
- **Incompatible** (renombrar, quitar o volver obligatorio un campo): sube `schema_version` a `2` y cambia el `$id` a `/v2`. Python debe aceptar la versión nueva antes de que Rails empiece a enviarla.
