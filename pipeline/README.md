# qhahua-etl

Worker Python de Qhahua. Escucha el canal `pipeline_jobs` de Postgres y procesa los trabajos de carga de datos que le encarga Rails.

La guía completa (instalación, arquitectura, `bin/dev`) está en el [README principal](../README.md).

## Comandos

```bash
uv sync                                   # instalar dependencias
ETL_DATABASE_URL=postgresql:///qhahua_development ETL_STORAGE_ROOT=../storage \
  uv run python -m qhahua_etl.worker      # correr el worker

uv run pytest                             # tests (usan la base qhahua_test)
uv run ruff check . && uv run ruff format .
uv run mypy

# precisión de la clasificación contra filas etiquetadas a mano (CSV descripcion,subcategoria)
uv run python -m qhahua_etl.catalog.accuracy --organization acme ~/etiquetas.csv
```

Las etiquetas reales no se guardan en el repo (es público): pásale la ruta del CSV.

## Variables de entorno

| Variable | Ejemplo | Uso |
| --- | --- | --- |
| `ETL_DATABASE_URL` | `postgresql:///qhahua_development` | Conexión a Postgres (obligatoria) |
| `ETL_STORAGE_ROOT` | `../storage` | Carpeta del servicio Disk de Active Storage, de donde se leen los Excel (obligatoria) |
| `ETL_TEST_DATABASE_URL` | `postgresql:///qhahua_test` | Base para los tests; si falta, se usa el ejemplo |

Los tests leen tablas reales. Las crea Rails: si cambia el esquema, corre `bin/rails db:test:prepare` desde la raíz. Cada test deshace sus cambios al terminar.

## Módulos

- `worker.py`: toma trabajos de `pipeline_jobs` y los despacha por `kind` (`build_handlers`), con reintentos y espera creciente. Cada handler cumple el `Protocol` `Handler` (`run` y `give_up`); un `PermanentError` falla sin reintentos.
- `ingestion/veritrade.py`: lector del Excel de Veritrade en tres etapas puras: `read_header` (periodo, registros declarados y dónde empieza la tabla), la hoja leída como texto y `type_rows` (columnas tipadas según `COLUMNS`, montos en `Decimal`, y una lista `errors` con columna y motivo por fila). Ninguna fila se descarta.
- `ingestion/enrichment.py`: `enrich` completa cada fila con funciones puras.
  - Atributos y clasificación: cada descripción distinta se procesa una vez.
  - `period_month` y `landed_unit_usd`: las divisiones se hacen con `Decimal` y HALF_UP.
  - `is_outlier`: precio atípico respecto de la mediana de su familia y unidad.
- `ingestion/items.py`: `PostgresItemRepository`, detrás del `Protocol` `ItemRepository`. Reemplaza las filas del lote en `normalized_import_items` con `DELETE` + `COPY` en una transacción, así que recargar no duplica.
- `ingestion/handler.py`: `IngestHandler`, el handler de `ingest`.
  - Pasa el lote a `processing`, lee el archivo y lo enriquece con el catálogo de la empresa.
  - Carga las filas y cierra el lote con su resumen.
  - El lote lo actualiza `PostgresBatchRepository` (`ingestion/batches.py`), con UPDATE condicionados al estado y filtrados por `organization_id`.
  - En cada paso guarda `current_step` (`Step`: `check`, `clean`, `classify`, `load`) para que la pantalla de carga muestre el avance.
- `shared/file_store.py`: `DiskFileStore`, detrás del `Protocol` `FileStore`, encuentra un archivo de Active Storage por su clave. R2 se agrega con el despliegue.
- `shared/job_queue.py`: `PostgresJobQueue`, detrás del `Protocol` `JobQueue`: toma con `FOR UPDATE SKIP LOCKED`, completa, reprograma o marca `failed`.
- `shared/contracts.py`: `validate(kind, payload)` revisa el `payload` de un trabajo contra su contrato en `contracts/` (raíz del repo) y devuelve los campos que fallan.
- `catalog/`: lee el catálogo de una empresa (reglas, materiales y marcas) con `PostgresCatalogRepository`, detrás del `Protocol` `CatalogRepository`. Toda consulta filtra por `organization_id`.
  - `normalize` limpia una descripción igual que el `match_key` de Rails.
  - `AttributeExtractor` lee capacidad (en ml), material y marca de cada descripción; si encuentra varios valores distintos, deja el dato vacío y lo marca en `ambiguous`.
  - `accuracy.py` mide cuánto acierta la clasificación: precisión por filas y por FOB, en total y por método.
  - `Classifier.for_catalog` clasifica cada descripción: primero `RuleStrategy` (reglas exactas) y después `SimilarityStrategy` (palabras casi iguales). Lo que no clasifica sale con su motivo de revisión (`ambiguous` o `unclassified`); ninguna fila se descarta.

## Tests con Excel

Los tests generan Excel inventados con la estructura real (`tests/ingestion/veritrade_file.py`, con `xlsxwriter`). No se suben archivos de Veritrade reales al repo.

## Dependencias

Se agregan con `uv add <paquete>` (o `uv add --dev <paquete>`), nunca con `pip`. `uv.lock` fija las versiones exactas y se sube al repo.
