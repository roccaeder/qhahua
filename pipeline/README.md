# qhahua-etl

Worker Python de Qhahua. Escucha el canal `pipeline_jobs` de Postgres y procesa los trabajos de carga de datos que le encarga Rails.

La guía completa (instalación, arquitectura, `bin/dev`) está en el [README principal](../README.md).

## Comandos

```bash
uv sync                                   # instalar dependencias
ETL_DATABASE_URL=postgresql:///qhahua_development \
  uv run python -m qhahua_etl.worker      # correr el worker

uv run pytest                             # tests
uv run ruff check . && uv run ruff format .
uv run mypy src
```

## Variables de entorno

| Variable | Ejemplo | Uso |
| --- | --- | --- |
| `ETL_DATABASE_URL` | `postgresql:///qhahua_development` | Conexión a Postgres (obligatoria) |

## Dependencias

Se agregan con `uv add <paquete>` (o `uv add --dev <paquete>`), nunca con `pip`. `uv.lock` fija las versiones exactas y se sube al repo.
