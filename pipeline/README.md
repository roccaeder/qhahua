# qhahua-etl

Worker Python de Qhahua. Escucha el canal `pipeline_jobs` de Postgres y procesa los trabajos de carga de datos que le encarga Rails.

La guía completa (instalación, arquitectura, `bin/dev`) está en el [README principal](../README.md).

## Comandos

```bash
uv sync                                   # instalar dependencias
ETL_DATABASE_URL=postgresql:///qhahua_development \
  uv run python -m qhahua_etl.worker      # correr el worker

uv run pytest                             # tests (usan la base qhahua_test)
uv run ruff check . && uv run ruff format .
uv run mypy
```

## Variables de entorno

| Variable | Ejemplo | Uso |
| --- | --- | --- |
| `ETL_DATABASE_URL` | `postgresql:///qhahua_development` | Conexión a Postgres (obligatoria) |
| `ETL_TEST_DATABASE_URL` | `postgresql:///qhahua_test` | Base para los tests; si falta, se usa el ejemplo |

Los tests leen tablas reales. Las crea Rails: si cambia el esquema, corre `bin/rails db:test:prepare` desde la raíz. Cada test deshace sus cambios al terminar.

## Módulos

- `worker.py`: toma trabajos de `pipeline_jobs` y los despacha por `kind` (`HANDLERS`), con reintentos y espera creciente.
- `shared/job_queue.py`: `PostgresJobQueue`, detrás del `Protocol` `JobQueue`: toma con `FOR UPDATE SKIP LOCKED`, completa, reprograma o marca `failed`.
- `shared/contracts.py`: `validate(kind, payload)` revisa el `payload` de un trabajo contra su contrato en `contracts/` (raíz del repo) y devuelve los campos que fallan.
- `catalog/`: lee el catálogo de una empresa (reglas, materiales y marcas) con `PostgresCatalogRepository`, detrás del `Protocol` `CatalogRepository`. Toda consulta filtra por `organization_id`.
  - `normalize` limpia una descripción igual que el `match_key` de Rails.
  - `AttributeExtractor` lee capacidad (en ml), material y marca de cada descripción; si encuentra varios valores distintos, deja el dato vacío y lo marca en `ambiguous`.
  - `Classifier.for_catalog` clasifica cada descripción: primero `RuleStrategy` (reglas exactas) y después `SimilarityStrategy` (palabras casi iguales). Lo que no clasifica sale con su motivo de revisión (`ambiguous` o `unclassified`); ninguna fila se descarta.

## Dependencias

Se agregan con `uv add <paquete>` (o `uv add --dev <paquete>`), nunca con `pip`. `uv.lock` fija las versiones exactas y se sube al repo.
