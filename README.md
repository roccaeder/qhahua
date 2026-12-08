# Qhahua

Aplicación de [qhahua.com](https://qhahua.com). Es un monorepo con dos partes:

- **Rails 8.1** (raíz del repo): la aplicación web.
- **Pipeline Python** (`pipeline/`): un worker que procesa trabajos de carga de datos (ETL) y que Rails le encarga a través de Postgres.

El plan completo está en `ARCHITECTURE_MVP.md`. Este README cubre cómo levantar y trabajar en el proyecto.

---

## Arquitectura

```text
┌──────────────┐   NOTIFY pipeline_jobs    ┌──────────────┐   LISTEN pipeline_jobs   ┌──────────────────┐
│  Rails 8.1   │ ────────────────────────▶ │ PostgreSQL 16│ ───────────────────────▶ │  Worker Python   │
│  (web)       │                           │              │                          │  (qhahua_etl)    │
└──────────────┘                           └──────────────┘                          └──────────────────┘
```

- Rails y el worker **no se hablan directamente**: se comunican mediante `LISTEN/NOTIFY` de Postgres en el canal `pipeline_jobs`.
- `NOTIFY` **no guarda mensajes**: si el worker no está escuchando en ese momento, el mensaje se pierde. Por eso, desde el Sprint 1 los trabajos se guardarán en una tabla `pipeline_jobs`, y `NOTIFY` solo servirá para avisar que hay algo nuevo.
- Cola, caché y websockets de Rails usan Solid Queue, Solid Cache y Solid Cable, todo sobre Postgres. No hay Redis.

---

## Stack

| Pieza | Versión | Notas |
| --- | --- | --- |
| Ruby | 4.0.10 | Fijada en `.ruby-version` (rbenv) |
| Rails | 8.1 | Importmap, Turbo, Stimulus, Tailwind v4, Propshaft |
| PostgreSQL | 16 | Homebrew en desarrollo |
| Python | 3.14 | Fijada en `pipeline/.python-version`; la instala `uv` |
| uv | 0.13+ | Gestor de Python y dependencias del pipeline |
| Tests Rails | Minitest | Carpeta `test/` |
| Tests Python | pytest | Carpeta `pipeline/tests/`; usan la base `qhahua_test` |

**Extensiones de Postgres** (migración `EnableExtensions`):

| Extensión | Para qué |
| --- | --- |
| `pg_trgm` | Búsqueda por similitud de texto (trigramas) |
| `fuzzystrmatch` | Comparación difusa (levenshtein, soundex) |
| `unaccent` | Buscar sin importar tildes (`"peru"` encuentra `"Perú"`) |

**Librerías del pipeline:** polars y fastexcel (lectura de Excel y procesamiento de tablas), psycopg 3 (Postgres), boto3 (Cloudflare R2, compatible con S3) y jsonschema (validación de contratos).

---

## Requisitos (macOS)

```bash
brew install postgresql@16 uv rbenv
brew services start postgresql@16
rbenv install            # instala la versión de .ruby-version
```

Comprueba que Postgres responde:

```bash
psql -d postgres -c "select version();"
```

No hace falta Docker ni Node para el desarrollo diario.

---

## Instalación desde cero

```bash
git clone <url-del-repo> qhahua
cd qhahua

# 1. Llave de credenciales: pídela o cópiala de tu gestor de contraseñas
#    y guárdala en config/master.key (nunca se sube al repo).

# 2. Gemas + bases de datos (crea qhahua_development y qhahua_test y corre migraciones)
bin/setup --skip-server

# 3. Dependencias del pipeline (uv descarga Python 3.14 si no lo tienes)
cd pipeline && uv sync && cd ..

# 4. Usuario de ejemplo para entrar en local (solo existe en desarrollo)
bin/rails db:seed
```

`config/database.yml` no necesita cambios: con el Postgres de Homebrew, Rails se conecta con tu usuario de macOS, sin contraseña.

### Entrar a la app en desarrollo

- Usuario: `admin@qhahua.test` · Contraseña: `qhahua-dev-2026` (lo crea `bin/rails db:seed`).
- Las semillas lo hacen miembro de dos empresas de ejemplo (Acme y Globex), para probar el selector del encabezado.
- No hay registro público: los usuarios entran por invitación. Un propietario o administrador invita desde **Miembros**; la persona nueva define su contraseña con un enlace que vence en 7 días.
- **Catálogo:** propietarios y administradores gestionan categorías, subcategorías, familias, unidades, materiales, marcas y reglas en la sección **Catálogo** del menú; las semillas cargan un ejemplo en Acme.
- **Correos:** en desarrollo no se envían; se abren en el navegador con `letter_opener` (por ejemplo, el de recuperación de contraseña). También se pueden ver en <http://localhost:3000/rails/mailers>.

---

## Estilos

Los colores, las fuentes y los componentes están en `app/assets/tailwind/application.css`. El tema claro u oscuro lo decide el sistema, así que las vistas no usan `dark:`.

| Colores | Uso |
| --- | --- |
| `canvas`, `surface`, `surface-2` | Fondos de página, tarjetas y zonas secundarias |
| `ink`, `muted` | Texto principal y secundario |
| `line`, `line-strong` | Divisores y bordes de campos |
| `accent`, `accent-soft`, `on-accent` | Color principal y texto encima de él |
| `cargo`, `good`, `warn`, `bad` (y `-soft`) | Avisos y estados |

| Componente | Clases |
| --- | --- |
| Botón | `btn` + `btn-primary`, `btn-secondary` o `btn-danger` |
| Enlace | `link`, `link-danger` |
| Campo | `field` (`field-inline` si no ocupa todo el ancho) |
| Tarjeta y tabla | `card`, `table` |
| Etiqueta | `pill` + `pill-accent`, `pill-good`, `pill-warn` o `pill-bad` |
| Aviso | `alert` + `alert-good` o `alert-bad` |

No se usan colores de la paleta de Tailwind (`bg-blue-600`): no existen y `test/design/design_system_test.rb` falla. Ese test también revisa el contraste. Los datos de aduana van con `font-mono`.

Las fuentes IBM Plex (licencia SIL OFL) se sirven desde `app/assets/fonts`.

**Pantallas sin sesión** (login, contraseñas, invitación) usan el layout `auth`. **Correos:** sus estilos van en `app/helpers/mailer_style_helper.rb`, el único lugar con colores escritos a mano; se ven en <http://localhost:3000/rails/mailers>.

**Menú lateral:** las opciones se definen en `app/helpers/navigation_helper.rb`. Una opción sin ruta se muestra como "pronto". Cada pantalla empieza con `render "shared/page_header", title: …`.

---

## Uso diario

```bash
bin/dev
```

Levanta tres procesos con foreman (definidos en `Procfile.dev`):

| Proceso | Qué hace |
| --- | --- |
| `web` | Servidor Rails en <http://localhost:3000> |
| `css` | Tailwind recompilando en cada cambio |
| `etl` | Worker Python escuchando `pipeline_jobs` |

- `http://localhost:3000/up` debe verse verde (health check).
- `Ctrl+C` detiene los tres. El worker cierra limpio: `Worker detenido`, código 0.
- Si un proceso muere, foreman detiene los demás. Revisa el primer error en las líneas de ese proceso.
- Otro puerto: `bin/dev -p 3001`.

---

## El worker Python

Código en [`pipeline/src/qhahua_etl/worker.py`](pipeline/src/qhahua_etl/worker.py). Toma los trabajos de la tabla `pipeline_jobs` (los crea Rails al subir un Excel) y los despacha según su `kind`:

1. Al arrancar procesa lo que quedó pendiente; después espera avisos (`LISTEN pipeline_jobs`) y revisa la cola cada `POLL_SECONDS` (1 s).
2. Toma cada trabajo con `FOR UPDATE SKIP LOCKED`: varios workers nunca toman el mismo.
3. Valida el `payload` contra su contrato en [`contracts/`](contracts/README.md). Si no cumple, el trabajo queda `failed` sin reintentos.
4. Si el handler falla, reintenta hasta `MAX_ATTEMPTS` (3) con espera creciente (30 s, 60 s); después, `failed` con el error en `last_error`. Un `PermanentError` (por ejemplo, un archivo que no es de Veritrade) falla de inmediato, sin reintentos.

Solo toma los `kind` que tienen handler en `build_handlers`. Hoy existe `ingest`:

1. Lee el Excel del lote, desde `storage/` en desarrollo.
2. Clasifica cada fila con el catálogo de la empresa y lee sus atributos.
3. Calcula el costo puesto unitario y marca los precios atípicos.
4. Carga las filas en `normalized_import_items`, reemplazando las del lote.
5. Deja el lote `completed`, con el periodo, los registros declarados, las filas leídas y cuántas tienen errores.

En cada paso guarda `import_batches.current_step` (`check`, `clean`, `classify`, `load`). La pantalla **Carga de archivos** lo pide cada 2 s mientras el lote está en proceso y muestra el avance sin recargar.

Si el worker se rinde, el lote queda `failed`. La pantalla del lote muestra el motivo (`last_error`) y, a quien puede subir archivos, el botón **Procesar de nuevo**, que lo devuelve a la cola sin duplicar filas. Las filas con errores se listan en esa misma pantalla, con su fila del Excel, la columna y el motivo.

### Correrlo solo

```bash
cd pipeline
ETL_DATABASE_URL=postgresql:///qhahua_development ETL_STORAGE_ROOT=../storage \
  uv run python -m qhahua_etl.worker
```

### Ver la cola

```bash
bin/rails runner "pp Ingestion::PipelineJob.unscoped.order(:id).last(5).map { |j| j.slice(:id, :kind, :status, :attempts, :last_error) }"
```

### Ver lo que leyó de un lote

```bash
bin/rails runner "pp Ingestion::ImportBatch.unscoped.order(:id).last(5).map { |b| b.slice(:id, :status, :period_from, :period_to, :declared_rows, :rows_read, :rows_with_errors) }"
```

### Ver las filas cargadas de un lote

```bash
bin/rails runner "pp Ingestion::NormalizedImportItem.unscoped.where(import_batch_id: Ingestion::ImportBatch.unscoped.maximum(:id)).group(:review_reason).count"
```

### Cómo se detiene

Atrapa `SIGINT` (`Ctrl+C`) y `SIGTERM` (foreman, Docker, Kamal). En vez de cortar en seco, termina lo que esté haciendo, cierra la conexión y sale con código 0. Revisa si debe detenerse cada `POLL_SECONDS` (1 segundo).

---

## Configuración y secretos

| Qué | Dónde | Notas |
| --- | --- | --- |
| Secretos de Rails | `config/credentials.yml.enc` | Se editan con `bin/rails credentials:edit` |
| Llave de credenciales | `config/master.key` | **Nunca se sube.** Guárdala en tu gestor de contraseñas |
| Conexión del worker | `ETL_DATABASE_URL` | En desarrollo va en `Procfile.dev`; no es secreta |
| Archivos subidos, para el worker | `ETL_STORAGE_ROOT` | En desarrollo, `../storage` (el servicio Disk de Rails) en `Procfile.dev` |
| Secretos de despliegue | `.kamal/secrets` | Solo referencias a variables o comandos, nunca valores |
| Claves de Cloudflare R2 | `config/credentials.yml.enc`, bajo `r2:` | Solo producción; en desarrollo y test los archivos van a disco |

Aún no se usa archivo `.env`. Hará falta cuando el worker necesite claves de Cloudflare R2. En producción, las variables las inyecta el despliegue.

### Cloudflare R2 (archivos subidos)

En producción, los Excel van directo del navegador a R2 (`config/storage.yml`, servicio `r2`). **Sin estas claves, producción no arranca.** Se cargan con `bin/rails credentials:edit`:

```yaml
r2:
  account_id: "…"         # ID de la cuenta de Cloudflare
  access_key_id: "…"      # token de API de R2 con permiso de lectura y escritura
  secret_access_key: "…"
  bucket: "qhahua-uploads"
```

El bucket necesita CORS para aceptar la subida desde el navegador (en Cloudflare: R2 → bucket → Settings → CORS Policy). Cambia el dominio por el de la app:

```json
[
  {
    "AllowedOrigins": ["https://app.ejemplo.com"],
    "AllowedMethods": ["PUT"],
    "AllowedHeaders": ["Content-Type", "Content-MD5", "Content-Disposition"],
    "MaxAgeSeconds": 3600
  }
]
```

El endpoint de subida de Active Storage (`/rails/active_storage/direct_uploads`) está apagado porque no pide sesión: las subidas las firma `Ingestion::DirectUploadsController`, solo para quien puede subir en esa empresa y solo un `.xlsx` de hasta 200 MB.

---

## Tests y calidad

### Rails

```bash
bin/rails test           # tests
bin/rubocop              # estilo
bin/brakeman             # seguridad
bin/ci                   # todo lo anterior + auditorías, igual que el CI
```

### Python (desde `pipeline/`)

```bash
uv run pytest            # tests; necesitan la base qhahua_test (bin/rails db:test:prepare)
uv run ruff check .      # lint
uv run ruff format .     # formato
uv run mypy              # tipos (estricto, src y tests)
```

### CI

`.github/workflows/ci.yml` corre en cada PR y en cada push a `main`:

| Job | Qué revisa |
| --- | --- |
| `scan_ruby` | Seguridad de Rails (Brakeman) y de las gemas (bundler-audit) |
| `scan_js` | Seguridad de las dependencias JavaScript (importmap audit) |
| `lint` | Estilo de Ruby (RuboCop) |
| `test` | Tests de Rails |
| `pipeline` | Python: `uv sync --locked` (falla si `uv.lock` está desactualizado), `ruff check`, `ruff format --check`, `mypy` (estricto, sobre `src` y `tests`) y `pytest` |

Para correr en local lo mismo que el job `pipeline`:

```bash
cd pipeline
uv sync --locked && uv run ruff check . && uv run ruff format --check . && uv run mypy && uv run pytest
```

---

## Estructura

```text
qhahua/
├─ app/ config/ db/ …          # Rails
│  └─ db/migrate/              # migraciones (incluye EnableExtensions)
├─ test/                       # tests Rails (Minitest)
├─ pipeline/                   # proyecto Python (uv)
│  ├─ pyproject.toml           # dependencias y configuración
│  ├─ uv.lock                  # versiones exactas (se sube al repo)
│  ├─ .python-version          # 3.14
│  └─ src/qhahua_etl/
│     └─ worker.py             # LISTEN pipeline_jobs
├─ Procfile.dev                # procesos de bin/dev
└─ .github/workflows/ci.yml
```

`pipeline/` queda fuera de la imagen Docker de Rails (`.dockerignore`): tendrá su propia imagen.

---

## Comandos útiles

| Tarea | Comando |
| --- | --- |
| Nueva migración | `bin/rails generate migration NombreEnCamelCase` |
| Aplicar migraciones | `bin/rails db:migrate` |
| Estado de migraciones | `bin/rails db:migrate:status` |
| Consola Rails | `bin/rails console` |
| Consola SQL | `bin/rails dbconsole` o `psql qhahua_development` |
| Borrar y recrear la base | `bin/setup --reset --skip-server` |
| Agregar librería Python | `cd pipeline && uv add <paquete>` |
| Agregar librería Python de desarrollo | `cd pipeline && uv add --dev <paquete>` |

---

## Problemas comunes

| Síntoma | Solución |
| --- | --- |
| `connection to server on socket ... failed` | Postgres no está corriendo: `brew services start postgresql@16` |
| `role "..." does not exist` | `createuser -s $(whoami)` |
| `extension "pg_trgm" is not available` | Faltan los módulos contrib: `brew reinstall postgresql@16` |
| `ActiveSupport::MessageEncryptor::InvalidMessage` | Falta `config/master.key` o es incorrecta |
| `KeyError: 'ETL_DATABASE_URL'` | Corriste el worker sin la variable; usa el comando de arriba |
| Puerto 3000 ocupado | `bin/dev -p 3001` o cierra el otro servidor |
| VS Code marca librerías Python como "no instaladas" | *Python: Select Interpreter* → `pipeline/.venv` |

---

## Hoja de ruta

### Sprint 0 (en curso)

- [x] R-0.1 · Aplicación Rails con Postgres y extensiones
- [x] R-0.3 · Pipeline Python con worker `LISTEN pipeline_jobs`
- [ ] R-0.4 · `contracts/` con JSON Schema y validación en Ruby y Python
- [x] R-0.5 · Job de Python en el CI (`pytest`, `ruff`, `mypy`)
- [ ] R-0.6 · Initializer de `BigDecimal` (redondeo HALF_UP) y cop `NoFloatMoney`

### Siguientes

**Sprint 1**: autenticación (`bin/rails generate authentication`), `organizations` y `memberships`, `Current.organization`, y las tablas `import_batches` y `pipeline_jobs`.

**Más adelante**: Cloudflare R2 para archivos, `structure.sql` cuando haya tablas particionadas o vistas materializadas (Sprint 2), y despliegue con Kamal.
