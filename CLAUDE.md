# CLAUDE.md · Qhahua

Guía para Claude (y para cualquier persona) que trabaje en este repo. Léela completa antes de cambiar código.

Qhahua es un **monolito modular en Rails 8.1** (Hotwire, sin SPA) más un **worker Python** (`pipeline/`) que hace el trabajo pesado: leer el Excel de Veritrade, limpiarlo, clasificarlo y generar los Excel de descarga. Rails y Python se comunican **solo** por PostgreSQL (`pipeline_jobs` + `LISTEN/NOTIFY`) y por Cloudflare R2. Nunca por HTTP.

- Plan de construcción: [docs/epics/EPIC-001-mvp-modular.md](docs/epics/EPIC-001-mvp-modular.md)
- Instalación y comandos: [README.md](README.md)

---

## 1. Reglas de trabajo (obligatorias)

1. **Git es manual.** Claude **no** crea ramas, no hace `git add`, `commit`, `push`, `merge`, `rebase`, `reset` ni `tag`, y no crea, edita ni mergea PRs. Esto está bloqueado en `.claude/settings.json`; no intentes rodearlo.
2. **La persona revisa todo.** Claude deja los cambios en el árbol de trabajo y, al terminar, ejecuta la skill **`/cerrar-tarea`**: verifica, resume, propone rama y mensaje de commit, y avisa. La persona decide si commitea.
3. **Nada sale del repo sin aprobación.** Crear issues o comentar en GitHub pide confirmación cada vez.
4. **Sin atribución a Claude** en commits, PRs ni código (`Co-Authored-By`, "Generated with…").
5. **Cambios pequeños y enfocados.** Una tarea = un cambio revisable. Si aparece trabajo extra, anótalo y pregunta; no lo mezcles.
6. **Pregunta antes de decidir algo de arquitectura** que este archivo o la epic no resuelvan (nuevo módulo, nueva dependencia, cambio de esquema compartido).
7. **No inventes resultados.** Si no corriste los tests, dilo. Si fallan, muestra la salida.

---

## 2. Arquitectura

### Módulos

| Módulo | Responsabilidad | Escribe en | Fachada pública |
| --- | --- | --- | --- |
| **Shared** | `Money`, `Result`, `EventBus`, `Current`, `OrganizationScoped` | — | — |
| **Identity** | Login, sesiones, organizaciones, roles | `users`, `sessions`, `organizations`, `memberships` | `Identity.authenticate`, `Identity.start_session`, `Identity.end_session`, `Identity.invite_member`, `Identity.change_role`, `Identity.remove_member` (en `app/services/identity.rb`); `Current.user`, `Current.organization` |
| **Catalog** | Taxonomía, reglas y exclusiones | tablas de catálogo | `Catalog.taxonomy_for`, `Catalog.add_rule`, evento `catalog.rule_added` |
| **Ingestion** | Carga del Excel de Veritrade hasta dejarlo limpio | `import_batches`, `pipeline_jobs`, `normalized_import_items` | `Ingestion.register_batch`, `Ingestion.enqueue_job`, evento `ingestion.batch_completed` |
| **Records** | Lista completa con filtros (solo lectura) | — | `Records::Filter`, `Records::SearchQuery` |
| **Review** | Análisis manual: decisiones auditables y reversibles | `review_items`, `review_decisions` | `Review.decide`, `Review.dismiss`, `Review.merge_groups`, `Review.revert`, eventos `review.decided` y `review.reverted` |
| **Exports** | Descargas de Excel asíncronas | `export_requests` | `Exports.request(organization:, user:, filter:)` |
| **Analytics** | Gráficos, simulador de costo puesto | vistas materializadas, `market_price_benchmarks`, `landed_cost_scenarios` | `Analytics::Dashboard.for` |

### Regla de dependencias

- Un módulo usa a otro **solo** por su fachada pública o reaccionando a sus **eventos** (`config/initializers/event_subscriptions.rb`).
- **Nunca** se escribe en tablas de otro módulo ni se usan sus modelos internos para escribir.
- Dirección permitida: `Identity, Catalog → Shared`; `Ingestion, Records, Review, Analytics → Catalog`; `Exports → Records` (y `Exports → Ingestion` solo para encolar con `Ingestion.enqueue_job`: `pipeline_jobs` es de Ingestion). Ningún módulo de negocio depende de `Analytics`, `Exports` ni `Review`.
- **Shared no depende de nadie.**

### Multiempresa

- Toda tabla de negocio tiene `organization_id` y se consulta desde `Current.organization`. **Ninguna consulta sale sin `organization_id`.**
- Cada recurso nuevo se agrega al test de aislamiento entre organizaciones.
- **Todo modelo de negocio incluye `OrganizationScoped`** (`app/models/concerns/`): limita las consultas a `Current.organization` y asigna la empresa a los registros nuevos. Sin empresa en contexto lanza `OrganizationScoped::MissingOrganizationContext`.
- Jobs y tareas de mantenimiento fijan la empresa con `Current.set(organization: org) { … }`. No uses `unscoped` salvo en tests.
- Test de aislamiento de un recurso nuevo, una línea: `assert_isolated_between_organizations MiModelo, attributes: { … }` (`test/test_helpers/organization_isolation_helper.rb`).

### Pantallas de catálogo

- **Cada tabla tiene su propia pantalla** en el menú (lista con búsqueda y paginación, y formulario aparte para crear y editar). No se juntan varias en un árbol o una sola vista.
- La asociación con otro registro se elige en ese formulario.
- **El catálogo describe tipos de producto.** La capacidad, el material y la marca son datos de cada registro (se leen de su descripción); nunca son categorías, subcategorías ni familias.
- Una pantalla nueva es una subclase de `Catalog::ResourcesController` con sus parciales `_head`, `_cells` y `_fields`.

### Autorización

- Una **policy por recurso** en `app/policies/` (`ImportBatchPolicy`), que hereda de `ApplicationPolicy` (niega todo por defecto). La matriz de permisos por rol está documentada ahí.
- Los controladores llaman `authorize recurso, :create?` antes de actuar; las vistas usan `allowed_to?(recurso, :create?)` para mostrar u ocultar botones.
- **Toda acción debe autorizar** o declarar `skip_authorization`; si se olvida, falla en desarrollo y en test (`Authorization::MissingAuthorization`).
- Cada policy nueva lleva un test por rol.

### Estructura de carpetas

Namespaces estándar de Rails, sin gemas extra. Cada módulo es una carpeta con su nombre dentro de cada tipo de archivo, más un archivo raíz con su fachada:

```text
app/models/<modulo>/        app/services/<modulo>.rb (fachada)   app/services/<modulo>/
app/queries/<modulo>/       app/policies/                        app/controllers/<modulo>/
app/views/<modulo>/         app/jobs/<modulo>/                   app/javascript/controllers/
app/shared/                 # Money, Result, EventBus
pipeline/src/qhahua_etl/<modulo>/   # ingestion/, catalog/, exports/, shared/
```

El worker Python despacha por `pipeline_jobs.kind` (`ingest`, `reapply`, `export`). Un `kind` nuevo = un handler nuevo, sin tocar los existentes.

### Shared: `Result` y `EventBus`

`app/shared/` se carga **una sola vez** (`autoload_once_paths`): se puede usar desde los initializers, no se recarga en desarrollo (si lo cambias, reinicia `bin/dev`) y **no puede usar clases del resto de la app**.

```ruby
# Toda fachada o servicio devuelve un Result
Result.ok(batch)                                   # éxito
Result.failure(:duplicate_file, batch_id: 12)    # falla esperada (código Symbol + detalles)
result.success? / result.failure? / result.value / result.error / result.details
# result.value en una falla lanza Result::NoValue

# Un módulo avisa un hecho; otros reaccionan sin conocerlo
EventBus.publish("ingestion.batch_completed", organization_id: org.id, batch_id: batch.id)
```

Las suscripciones van **todas** en `config/initializers/event_subscriptions.rb`, y cada una solo encola un job. Nombres de evento: `<modulo>.<hecho_en_pasado>`. El payload siempre lleva `organization_id`. Si un suscriptor falla, el error se reporta con `Rails.error` y los demás siguen. En tests, cancela las suscripciones con `EventBus.unsubscribe` en el `teardown`.

---

## 3. Principios de diseño

### SOLID, aplicado a este repo

- **S — Responsabilidad única.** Controladores delgados: autorizan, llaman a una fachada o servicio y renderizan. Modelos: asociaciones, validaciones y scopes simples. La lógica de negocio va en servicios; las consultas complejas, en Query Objects.
- **O — Abierto/cerrado.** Se extiende agregando clases, no editando `case`/`if` largos: nueva exportación = subclase de `BaseExport`; nuevo comando de revisión = nueva clase en `Review::Commands` registrada en el mapa; nuevo `kind` en el worker = nuevo handler.
- **L — Sustitución de Liskov.** Las subclases y estrategias respetan el contrato de su base (mismos argumentos, mismo tipo de retorno, sin excepciones nuevas). Si una subclase necesita "desactivar" un método, el diseño está mal.
- **I — Segregación de interfaces.** Fachadas pequeñas con lo que el resto necesita. No expongas modelos internos.
- **D — Inversión de dependencias.** Los servicios reciben sus colaboradores (por argumento con valor por defecto) para poder probarlos. En Python, las etapas dependen de protocolos (`typing.Protocol`), no de implementaciones concretas.

### Clean Code

- Nombres que revelan intención, en inglés en el código y en español en la UI y la documentación.
- Métodos cortos que hacen una cosa; un nivel de abstracción por método.
- Sin números ni textos mágicos: constantes con nombre.
- Sin comentarios que repiten el código; comenta el **por qué**.
- Errores explícitos: los servicios devuelven `Result.ok(valor)` / `Result.failure(:motivo, detalles)`; las excepciones quedan para lo excepcional.
- Sin código muerto ni código comentado.
- Regla del boy scout, **solo dentro del alcance** de la tarea.

### Patrones de diseño: dónde se usan

| Patrón | Dónde | Cuándo NO usarlo |
| --- | --- | --- |
| Facade | Entrada pública de cada módulo | Dentro del propio módulo |
| Command | `Review::Commands::*` (auditable y reversible) | Acciones sin auditoría ni deshacer |
| Template Method | `Exports::BaseExport` y subclases | Si solo hay una variante |
| Strategy | Clasificación (reglas → similitud → ML) en Python; costo puesto por régimen | Si solo hay un algoritmo |
| Adapter | Formatos de Veritrade en Python | Mientras haya un solo formato |
| Pipeline | Etapas de ingesta (convertir, normalizar, clasificar, cargar) | — |
| State Machine | `import_batches.status`, `export_requests.status` | Estados sin transiciones con reglas |
| Observer / eventos | `EventBus` sobre `ActiveSupport::Notifications`; progreso por Turbo Streams | Llamadas que necesitan respuesta síncrona |
| Query Object | `Records::SearchQuery`, `Analytics::*Query` | Un `where` simple: usa un scope |
| Filter Object | `Records::Filter` (se reutiliza en la descarga) | — |
| Presenter | Formato de montos y fechas en vistas | — |
| Policy Object | Autorización por recurso (`ImportBatchPolicy#create?`) | — |
| Builder | `Analytics::ChartBuilder` (JSON para Chart.js) | — |
| Repository | Python lee el catálogo (reglas, materiales, marcas) sin conocer Active Record | En Rails: usa Active Record |
| Value Object | `Money` (BigDecimal, redondeo HALF_UP) | — |

**Regla anti-sobreingeniería:** usa un patrón solo cuando resuelve una variación o un requisito real que ya existe. Si dudas, empieza simple y refactoriza cuando aparezca la segunda variante.

---

## 4. Convenciones de código

### Ruby / Rails

- Estilo: `rubocop-rails-omakase`. `bin/rubocop` debe pasar sin errores.
- **Dinero:** siempre `BigDecimal` / `Money`, columnas `numeric`. **Nunca `Float`** para montos: el cop `Qhahua/NoFloatMoney` marca `.to_f` y `Float(...)` sobre valores con nombre de dinero. Para mostrar un monto, `Money#to_s` o `Money#to_compact_s`.
- Paginación por cursor (keyset), **nunca `OFFSET`**.
- Migraciones reversibles, con índices para cada `organization_id` y cada clave foránea.
- Hotwire: Turbo Frames para filtrar sin recargar; Turbo Streams para progreso y respuestas; Stimulus para interacción (`upload`, `progress`, `review_shortcuts`, `chart`, `simulator`).
- Jobs idempotentes: pueden ejecutarse dos veces sin duplicar efectos.

### Interfaz (componentes en `app/assets/tailwind/application.css`)

- Letra base de 14 px en toda la app; `.note` (12 px) para lo secundario. No agregues `text-sm` ni `text-base` sueltos.
- Todas las pantallas usan el mismo contenedor del layout; los formularios van en una tarjeta angosta (`card max-w-md`).
- Botones: `.btn` (36 px) o `.btn btn-sm` (32 px). Un solo `.btn-primary` por pantalla. Acciones repetidas por fila: `.btn-ghost` y `.btn-ghost-danger` (rojo solo al pasar el mouse).
- `.link` (subrayado) solo para enlaces dentro de un texto; las acciones son botones.
- Dentro de una tarjeta, separa con líneas o espacio, no con otra caja con borde.

### Python (`pipeline/`)

- Python 3.14, gestionado con `uv` (`uv add`, nunca `pip`).
- Tipado estricto: `uv run mypy` sin errores (modo estricto, revisa `src` y `tests`). `uv run ruff check .` y `uv run ruff format .`.
- Funciones puras en las etapas; el acceso a base de datos y R2 queda en `shared/` detrás de protocolos.
- Polars para datos tabulares; `Decimal` para dinero.
- Tomar trabajos con `SELECT … FOR UPDATE SKIP LOCKED`.

---

## 5. Tests y verificación

| Qué | Comando |
| --- | --- |
| Tests Rails | `bin/rails test` |
| Estilo y seguridad Rails | `bin/rubocop`, `bin/brakeman --no-pager`, `bin/bundler-audit` |
| Todo el CI local | `bin/ci` |
| Tests Python | `cd pipeline && uv run pytest` |
| Lint y tipos Python | `cd pipeline && uv run ruff check . && uv run ruff format --check . && uv run mypy` |

- Todo servicio, comando, query object y política nuevos llevan test.
- Bug corregido = test que lo reproduce.
- Tests de aislamiento: un usuario de la organización A nunca ve datos de la B.

### Definición de terminado

- [ ] Cumple los criterios de aceptación de la historia de la epic.
- [ ] Tests nuevos y existentes en verde; lint y tipos sin errores.
- [ ] Respeta la regla de dependencias entre módulos y el filtro por `organization_id`.
- [ ] Sin `Float` para dinero ni `OFFSET` para paginar.
- [ ] README o docs actualizados si cambia cómo se instala o usa algo.
- [ ] `/cerrar-tarea` ejecutada: resumen, rama y commit propuestos.
