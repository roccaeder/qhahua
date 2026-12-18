# EPIC-001 · MVP modular de Qhahua

| | |
| --- | --- |
| **Estado** | Borrador para revisión |
| **Fuente** | Diseño "Radar de Importación · Módulos del MVP" v1 (26-nov-2026) |
| **Stack** | Rails 8.1 (Hotwire, Tailwind, Solid Queue/Cache) · PostgreSQL 16 · Python 3.14 (`uv`, Polars) · Cloudflare R2 |
| **En GitHub** | Epic [#8](https://github.com/roccaeder/qhahua/issues/8); un milestone por parte. Los códigos de este documento (ID-01, SH-02…) son solo para planificar: en GitHub cada historia se identifica por su número. |

## Objetivo

Que un analista pueda **subir el Excel de Veritrade**, ver cómo se procesa, **revisar a mano** lo que el sistema no clasificó con confianza, **consultar la lista completa** con filtros, ver **gráficos y el simulador de costo puesto**, y **descargar** lo filtrado en Excel. Todo separado por empresa (multiempresa) y construido como módulos que se pueden extender sin tocar el interior de los demás.

## Alcance

Siete módulos: Shared, Identity, Catalog, Ingestion, Records, Review, Exports y Analytics (ver `CLAUDE.md` §2). El worker Python procesa los trabajos `ingest`, `reapply` y `export`.

## Fuera de alcance

- Simulador "desde góndola" (PVP → Target FOB): requiere precios retail, que aún no existen.
- Scraping de tiendas y ventas del ERP (módulos futuros).
- Nombres de grupo con IA (LLM): después de la Parte 5 y solo como último recurso, si la medición de precisión (#94) lo justifica. El agrupamiento con `scikit-learn` sí está dentro del alcance (#90).
- `packwerk` (solo cuando crezca el equipo).

## Principios que aplican a toda la epic

- Regla de dependencias entre módulos: fachadas y eventos, nunca tablas ajenas.
- Toda tabla de negocio con `organization_id`; test de aislamiento por recurso.
- Dinero en `BigDecimal`/`Decimal`, nunca `Float`. Paginación por cursor, nunca `OFFSET`.
- SOLID, Clean Code y los patrones indicados en `CLAUDE.md` §3, sin sobreingeniería.
- Cada historia termina con `/cerrar-tarea`; git y PRs los hace la persona.

---

## Decisiones abiertas (resolver antes de empezar la fase indicada)

| # | Tema | Contexto | Propuesta | Fase |
| --- | --- | --- | --- | --- |
| D1 | Nombre del paquete Python | El diseño dice `pipeline/radar_etl/`; el repo ya usa `pipeline/src/qhahua_etl/`. | Mantener `qhahua_etl` y la misma estructura interna. | F0 |
| D2 | Namespace de `User`, `Session` y `Current` | El diseño los pone en `app/models/identity/` y `app/shared/`; el generador de Rails 8 los crea en la raíz (`User`, `Session`, `Current`). | ✅ **Resuelta (30-nov-2026):** `User`, `Session` y `Current` donde los crea Rails; `Organization` y `Membership` en `Identity::`. | F1 |
| D3 | Correo (SES) | El diseño usa SES para recuperar contraseña y avisar descargas; la guía inicial decía "sin correo por ahora". | ✅ **Resuelta:** Action Mailer con `letter_opener` en desarrollo; SES al desplegar (TR-04). | F1 |
| D4 | `citext` para `users.email_address` | El ERD usa `citext`; la extensión no está habilitada. | ✅ **Resuelta:** columna `string`, normalizada en Rails (`strip.downcase`, como el generador) con índice único. Sin `citext`. | F1 |
| D5 | Particionado de `normalized_import_items` | PK compuesta con `period_month`: implica tabla particionada. | ✅ **Resuelta (8-dic-2026):** sin particionar por ahora; índice por empresa y mes. Se revisa si el volumen lo pide. | F3 |
| D6 | Chart.js | Sin Node: cargarlo por importmap. | `bin/importmap pin chart.js`. | F7 |
| D7 | Roles | owner, admin, analyst y viewer. | ✅ **Resuelta:** owner = todo + borrar la empresa y cambiar dueños; admin = usuarios, catálogo y reglas; analyst = subir Excel, revisar, ver y descargar; viewer = ver y descargar. Se implementa en ID-04. | F1 |

---

## Mapa de fases

```text
F0 Fundaciones ─▶ F1 Identity ─▶ F2 Catalog ─▶ F3 Ingestion ─┬─▶ F4 Records ─▶ F6 Exports
                                                             ├─▶ F5 Review
                                                             └─▶ F7 Analytics
```

F4, F5 y F7 pueden avanzar en paralelo una vez terminada F3. F6 necesita F4 (reutiliza `Records::Filter`).

### Orden de trabajo (partes)

Las historias de Shared se trabajan **justo antes de que alguien las use**, no todas al inicio. Así, la primera parte ya deja algo visible: iniciar sesión y elegir empresa.

| Parte | Historias | Resultado visible |
| --- | --- | --- |
| 1 | SH-02, SH-04, ID-01 a ID-06, SH-05 | Login, recuperación de contraseña, empresas, roles y gestión de miembros |
| 2 | F2 Catalog | Taxonomía, atributos de producto, importadores, proveedores, reglas y clasificación |
| 3 | SH-01, F3 Ingestion, CA-02 | Subir el Excel y verlo procesarse |
| 4 | SH-03, F4 Records, F6 Exports | Lista completa y descarga |
| 5 | F5 Clasificación y revisión | Grupos sugeridos y revisión por grupo con memoria |
| 6 | F7 Analytics, transversales | Gráficos, simulador y despliegue |

Tamaños: **S** ≤ 1 día · **M** 2–3 días · **L** 4–5 días (estimación inicial, se ajusta al refinar).

---

## F0 · Fundaciones (Shared y Sprint 0)

### SH-01 · Contratos JSON Schema Rails ↔ Python (R-0.4) · M
- Carpeta `contracts/` con `ingest.schema.json` (v1) para el `payload` de `pipeline_jobs`. `reapply` y `export` se agregan con sus trabajos (Partes 4 y 5).
- Python valida al tomar el trabajo (`jsonschema`). Rails no valida en cada envío, porque el payload lo arma su propio código: un test (`assert_matches_contract`) comprueba que cumple el contrato, sin gemas (decisión del 8-dic-2026).
- Los mismos fixtures de `contracts/fixtures/` en los tests de los dos lados.
- **Aceptación:** Python rechaza un payload inválido nombrando el campo; los fixtures dan el mismo resultado en los dos lados.

### SH-02 · Job de Python en el CI (R-0.5) · S
- Job `pipeline` en `.github/workflows/ci.yml`: `uv sync`, `ruff check`, `ruff format --check`, `mypy src`, `pytest`.
- Agregarlo a los checks obligatorios del ruleset de `main`.
- **Aceptación:** un error de tipos o de lint en Python hace fallar el PR.

### SH-03 · `Money` y regla contra `Float` (R-0.6) · M
- **Patrón:** Value Object. `Money` inmutable sobre `BigDecimal`, redondeo HALF_UP, moneda explícita (USD, PEN), aritmética y comparación.
- Initializer de `BigDecimal` con modo de redondeo HALF_UP.
- Cop de RuboCop `NoFloatMoney` que marca `Float`/`to_f` en atributos o columnas de dinero.
- **Aceptación:** tests de redondeo en los límites (x.xx5); el cop falla sobre un ejemplo con `to_f`.
- **Hecho (#11):**
  - **`Money`** (`app/shared/money.rb`): BigDecimal inmutable con moneda, igualdad por valor, `+`, `-`, `*` por un número, comparación, `round` a centavos con HALF_UP, `to_s` ("US$ 1.234,58") y `to_compact_s` ("US$ 48,9 k"). Rechaza `Float`. Mezclar monedas lanza `Money::CurrencyMismatch`. Primer uso: el FOB por revisar de `Ingestion::BatchStatsQuery`.
  - **Cop `Qhahua/NoFloatMoney`** (`lib/rubocop/cop/qhahua/`): marca `.to_f` y `Float(...)` sobre valores con nombre de dinero en `app/` y `lib/`. Rails no carga `lib/rubocop` (no hay rubocop en producción).
  - **Descartado, contra la sobreingeniería:** PEN (todas las columnas son en dólares; entra con el simulador de la Parte 6); el initializer global de `BigDecimal` (su modo es por hilo y no llegaría a los hilos de Puma: `Money` redondea de forma explícita); `money.py` y la prueba de que Ruby y Python redondean igual, que pasan a la primera historia de Exports, la primera que redondea en Python.

### SH-04 · `Result` y `EventBus` · S
- `Result.ok(value)` / `Result.failure(code, details)` con `success?`, `value`, `error`.
- `EventBus.publish/subscribe` sobre `ActiveSupport::Notifications`, con nombres `<modulo>.<hecho>` y payload validado (claves obligatorias).
- `config/initializers/event_subscriptions.rb` vacío y documentado.
- **Aceptación:** tests de publicación/suscripción; un suscriptor que falla no rompe al publicador (se registra el error).

---

## F1 · Identity (login y accesos)

> Incluye SH-05 (`OrganizationScoped`), que es de Shared pero necesita la tabla `organizations` de ID-02.

### ID-01 · Autenticación con el generador de Rails 8 · M
- `bin/rails generate authentication`: `users`, `sessions`, login, logout y recuperación de contraseña.
- `rate_limit` de 10 intentos cada 3 minutos en el login; mensaje de error que no revela qué dato falló.
- Vistas con Tailwind.
- **Aceptación:** login, logout y recuperación funcionan; el intento 11 en 3 minutos se bloquea; tests de controlador.
- **Decisiones:** D2, D3, D4.

### ID-02 · Organizaciones y membresías · M
- `Identity::Organization` (`name`, `slug` único) y `Identity::Membership` (`user`, `organization`, `role`).
- `Current.organization` resuelto desde la URL `/o/:slug`; un usuario sin membresía recibe 404.
- **Aceptación:** un usuario ve solo sus organizaciones; tests de modelo y de acceso.

### SH-05 · `OrganizationScoped` y test de aislamiento · M
- Concern que exige `organization_id`, agrega `belongs_to :organization` y scope por `Current.organization`.
- Test de aislamiento reutilizable: dado un recurso, verifica que la organización B no lo lee ni lo modifica.
- **Aceptación:** consultar un modelo con el concern sin `Current.organization` lanza un error explícito.
- **Depende de:** ID-02.

### ID-03 · Elegir organización tras el login · S
- Una sola organización: entra directo. Varias: pantalla para elegir.
- **Aceptación:** sigue el flujo "¿Más de una organización?" del diseño.

### ID-04 · Policies y roles · M
- **Patrón:** Policy Object. `ApplicationPolicy` base y una por recurso (`ImportBatchPolicy`, `ReviewItemPolicy`…).
- Matriz de permisos owner/admin/analyst/viewer (decisión D7), documentada en la policy base.
- **Aceptación:** un viewer no puede subir archivos ni decidir revisiones; tests por rol.

### ID-06 · Gestión de miembros · M
- El generador de Rails no incluye registro: los usuarios entran **por invitación**. Un owner o admin agrega a alguien por email y le asigna un rol; si el usuario no existe, se crea y recibe un enlace para definir su contraseña.
- Cambiar el rol de un miembro y quitarlo de la empresa (sin borrar al usuario, que puede pertenecer a otras).
- Siempre debe quedar al menos un owner.
- **Aceptación:** invitar, cambiar rol y quitar funcionan según la matriz de D7; no se puede quitar al último owner; tests por rol.

### ID-05 · Fachada `Identity` · S
- `Identity.authenticate(email:, password:)` devuelve `Result`; el controlador de sesiones la usa.
- **Aceptación:** el controlador no conoce `User.authenticate_by`; test de la fachada.

---

## F2 · Catalog (catálogo y entidades)

Issues de la parte, en orden: CA-01 (#37), CA-06 (#38), CA-03 (#40), CA-04 (#41), CA-07 (#42), CA-05 (#43). CA-02 (#39) se movió a la Parte 3: necesita los nombres reales del Excel.

### CA-01 · Taxonomía de 3 niveles · M
- `categories` → `subcategories` → `product_families`. Cada familia apunta a una unidad (`units`: nombre y abreviatura) que la empresa administra.
- Una pantalla por tabla (Categorías, Subcategorías, Familias y Unidades) con búsqueda, filtro por padre y paginación por cursor. La asociación se elige en el formulario y es obligatoria.
- Sin patrón Composite: con tres niveles fijos bastan tres modelos.
- Los niveles son tipos de producto (Termos → Termo, Termo para comida). La capacidad, el material y la marca se guardan en cada registro (CA-07), nunca como nivel del catálogo.
- Cada empresa tiene su propia taxonomía; la ven y gestionan owner y admin.
- Todo por organización.
- **Aceptación:** cada nivel se administra en su pantalla; no se puede borrar un nodo con hijos o registros asociados.
- **Cambio (#89):** en la interfaz los niveles se llaman **Segmento › Categoría › Subcategoría**; en el código y en las tablas siguen siendo `categories` › `subcategories` › `product_families`.

### CA-02 · Importadores, proveedores canónicos y alias · M
- `importers` (RUC único por organización), `canonical_suppliers`, `supplier_aliases` (`raw_name`, `similarity_score`, `review_status`).
- Búsqueda por similitud con `pg_trgm` y `unaccent`.
- **Aceptación:** "ACME CO., LTD" y "Acme Co Ltd" se proponen como el mismo proveedor; tests con nombres inventados (el repo es público).
- **Cerrada sin código (#39, 8-dic-2026):** se revisó el alcance con el Excel real (3.750 filas), como pedía la historia.
  - **Importadores:** el archivo trae un solo RUC con un solo nombre. El RUC ya identifica al importador y cada fila lo guarda (`normalized_import_items.importer_tax_id`); no hace falta la tabla `importers`.
  - **Proveedores:** 15 nombres distintos y ninguna variante por mayúsculas, puntuación o sufijos ("CO., LTD" frente a "Co Ltd"). Solo dos pares se parecen, y en ambos el país de origen es distinto.
  - **Decisión:** no se construyen `canonical_suppliers`, `supplier_aliases`, la búsqueda por similitud ni `Catalog.merge_suppliers`: no tendrían uso real con estos datos. Si un archivo futuro trae variantes del mismo proveedor, se abre una historia nueva con ese caso.

### CA-03 · Reglas de clasificación · M
- `classification_rules` (palabras clave → familia), con su pantalla. Únicas por empresa sin importar mayúsculas ni tildes (`match_key`).
- La regla dice solo qué producto es: apunta a una familia. Capacidad, material y marca salen de la misma descripción (CA-07).
- Sin tipos de regla ni prioridad numérica: si coinciden varias, gana la de más palabras; si empatan, la fila va a revisión como ambigua (lo aplica CA-05).
- **Ninguna fila se descarta:** no hay lista de exclusión ni "fuera de mercado". Un producto distinto (por ejemplo, una hielera) recibe su propia categoría. Las filas que ninguna regla clasifica quedan **sin clasificar** y se resuelven en la revisión.
- El origen de la regla y `Catalog.add_rule` llegan con Review (Parte 5). `Catalog.merge_suppliers` no se construye (ver CA-02).
- **Aceptación:** una regla siempre lleva a una familia de la misma empresa; "Termo" y "TÉRMO" no se registran dos veces.
- **Cambio (15-dic-2026):** "fuera de mercado" vuelve como **marca**, no como exclusión: la fila sigue clasificada y cuenta en los totales (#92).

### CA-04 · Repository para Python · M
- **Patrón:** Repository. `qhahua_etl/catalog/repository.py` lee reglas, materiales y marcas con SQL, sin conocer Active Record, detrás del `Protocol` `CatalogRepository`. Toda consulta filtra por `organization_id`.
- Solo lo que la clasificación usa. No hay alias de proveedores (ver CA-02).
- El job de Python del CI tiene Postgres y crea las tablas con `bin/rails db:prepare`: el esquema sigue viniendo de Rails.
- **Aceptación:** tests de Python con una base de prueba y dos empresas; tipado estricto.

### CA-05 · Estrategias de clasificación en Python · L
- **Patrón:** Strategy. `RuleStrategy` → `SimilarityStrategy`, detrás del `Protocol` `ClassificationStrategy`. Cada una devuelve familia, confianza y método, o no responde si no está segura.
- Reglas: coinciden si todas sus palabras están en la descripción, en cualquier orden y como palabras completas. Similitud: lo mismo, pero con palabras casi iguales (plurales, errores de tipeo) usando `difflib`.
- Lo dudoso lleva un motivo de revisión: ambigua (con las familias candidatas) o sin categoría. Ninguna fila se descarta.
- Encadenamiento: la primera estrategia que responde decide.
- Sin `MlStrategy` declarada: el `Protocol` deja el lugar para agregarla. El precio atípico se marca en IN-05 (decisión del 8-dic-2026).
- **Aceptación:** tests por estrategia y del encadenamiento; agregar una estrategia no modifica las existentes.

### CA-06 · Materiales y marcas · S
- `materials` y `brands`, cada una con su pantalla. Los nombres no se repiten, sin distinguir mayúsculas.
- Sin tabla de rangos de capacidad: la capacidad se lee de la descripción de cada registro (CA-07).
- Sin variantes de marca: cómo se reconocen las escrituras distintas se resuelve al extraer (CA-07), si hace falta.
- **Aceptación:** "Kallpa" y "KALLPA" son la misma marca (tests con marcas inventadas); una empresa no ve los de otra.

### CA-07 · Extraer material, capacidad y marca en Python · M
- Limpia la descripción igual que el `match_key` de Rails (sin tildes, mayúsculas ni caracteres de control), reconoce capacidad (ml, cc, L, oz; siempre en ml con `Decimal`), material y marca, y marca los casos dudosos. Sin IA.
- Material y marca se reconocen por su nombre completo en el catálogo; si se solapan, gana el más largo ("Acero inoxidable" sobre "Acero").
- Varios valores distintos en una descripción (dos capacidades, dos materiales) dejan el dato vacío y marcado como dudoso; si no aparece, queda vacío.
- Las abreviaturas ("INOX") quedan fuera: se decide cómo reconocerlas con el Excel real (decisión del 8-dic-2026).
- **Aceptación:** "24OZ" da unos 710 ml y "1.9 LT" da 1900 ml; tests con descripciones inventadas.

---

## F3 · Ingestion (carga del Excel)

Issues de la parte, en orden: IN-02 (#56), IN-01 (#55), SH-01 (#9), IN-03 (#57), IN-04 (#58), IN-05 (#59), IN-06 (#60), IN-07 (#61) y CA-02 (#39). SH-03 (#11) pasó a la Parte 4: en esta parte los montos los calcula Python con `Decimal`.

Decisiones del 8-dic-2026, contra la sobreingeniería: un solo lector de Veritrade (sin Adapter hasta que aparezca un segundo formato), sin paso a Parquet, sin `raw_customs_records` ni retención de 90 días (el original queda en R2 y los errores van en la fila cargada), sin particionar `normalized_import_items` y sin `ProgressBroadcastJob`.

### IN-01 · Subida directa a R2 · M
- Active Storage con servicio R2 (`local` en desarrollo); direct upload desde Stimulus (`upload`) de hasta **200 MB** sin pasar por Rails (decisión del 8-dic-2026).
- Credenciales en `credentials`; CORS del bucket para el dominio.
- Se trabaja después de IN-02: la subida crea el lote con `Ingestion.register_batch`.
- **Aceptación:** un archivo de 200 MB sube sin saturar Puma; tipo y tamaño validados.

### IN-02 · Lote de importación y máquina de estados · M
- **Patrones:** Facade + State Machine. `Ingestion.register_batch(organization:, user:, blob:)` crea `import_batches` en `pending`.
- Transiciones `pending → queued → processing → completed | failed` y `failed → queued`, cada una validada con un UPDATE condicionado al estado actual (Rails y Python tocan el mismo lote).
- `file_checksum`: el MD5 que Active Storage calcula en el navegador. El mismo archivo no se carga dos veces en una empresa (sin sha256: obligaría a descargar de nuevo el archivo).
- **Aceptación:** una transición inválida devuelve `Result.failure`; un archivo duplicado se rechaza con un mensaje claro.

### IN-03 · Cola `pipeline_jobs` y despacho · M
- Tabla `pipeline_jobs` (`kind`, `status`, `payload`, intentos, `run_after`, error). `Ingestion::EnqueueBatch` pasa el lote a `queued`, inserta el trabajo y hace `pg_notify`, en una sola transacción y en la misma petición de la subida: sin Active Job, porque encolar tarda milisegundos (decisión del 8-dic-2026). Un test comprueba el payload con el contrato `ingest` (SH-01).
- El worker solo toma los `kind` con handler; el de `ingest` llega con IN-04 (#58). Cuando el trabajo agota los reintentos, el handler de `ingest` pasa el lote a `failed` (IN-04).
- Worker Python: `LISTEN`, toma trabajos con `FOR UPDATE SKIP LOCKED`, despacha por `kind`, reintenta con backoff y marca `failed` con el error.
- Al arrancar, procesa los trabajos pendientes (un `NOTIFY` perdido no deja trabajo colgado).
- **Aceptación:** dos workers no toman el mismo trabajo; un worker que se reinicia recupera lo pendiente.

### IN-04 · Leer el Excel de Veritrade · L
- Un lector del formato Veritrade (cabecera con periodo y registros declarados; unas 30 columnas), con `fastexcel` y Polars. Etapas puras y probables por separado: leer, validar y tipar.
- Ninguna fila se descarta: las inválidas siguen con sus errores (fila, columna y motivo).
- Se guarda la diferencia entre registros declarados y filas leídas.
- **Aceptación:** un Excel de prueba inventado, con la estructura real, da `rows_read` y errores correctos.
- **Hecho (#58):** el formato real trae 56 columnas; se tipan 48 y no se leen las 8 de precio unitario (se derivan de los totales). Las obligatorias son `Fecha`, `Partida Aduanera`, `Importador`, `Descripcion Comercial`, `Qty 1`, `Und 1`, `U$ FOB Tot` y `U$ CIF Tot`. El lote guarda `period_from`, `period_to`, `declared_rows`, `rows_read` y `rows_with_errors`, y queda `completed` tras leer (IN-05 agrega la carga antes del cierre). Un archivo que no es de Veritrade falla sin reintentos (`PermanentError`) y el lote queda `failed`. El worker lee los archivos con `DiskFileStore`; **`R2FileStore` queda para el despliegue (Parte 6).**
- **Cambio (#87):** las columnas obligatorias pasan a ser las de precio (`Partida Aduanera`, `Qty 1`, `U$ FOB Tot`) y las de clasificación (`Descripcion Comercial`, `Descripcion de la Partida Aduanera`, `Descripcion2` … `Descripcion5`), para aceptar el export reducido de Veritrade (30 columnas). Las descripciones secundarias pueden venir vacías por fila. `Fecha`, `Importador`, `Und 1` y `U$ CIF Tot` quedan opcionales: sin `Fecha` la fila no tiene fecha y sin CIF no hay costo puesto.

### IN-05 · Cargar `normalized_import_items` · L
- Tabla con `organization_id`, `import_batch_id`, `period_month`, las columnas del Excel, los atributos (CA-07), la clasificación (CA-05) y los errores de la fila. Índice por empresa y mes; sin particionar.
- Carga con `COPY` en una transacción que primero borra las filas del lote; cálculo de `freight_usd`, `insurance_usd` y `landed_unit_usd`; marca de `is_outlier` (motivo de revisión "precio atípico", movido desde CA-05).
- Publica `ingestion.batch_completed` (antes IN-08). Los `review_items` los crea Review (Parte 5) al escuchar el evento.
- **Hecho (#59):** el worker completa cada fila y la carga con `COPY` (borra antes las del lote, en una transacción).
  - **Costo puesto:** `landed_unit_usd = (CIF + Ad Valorem + ISC + Derechos Espec. + Sobretasa + AntiDumping) / Qty 1`, sin IGV ni IPM, que se recuperan como crédito fiscal. Coincide con la columna `U$ (CIF + Imp) Und 1` de Veritrade en 3.750 de 3.750 filas de un Excel real.
  - **Flete y seguro:** se copian del Excel.
  - **Precio atípico:** el FOB unitario se compara con la mediana de su familia y unidad dentro del lote; es atípico si está más de 3 veces por encima o por debajo, en grupos de 5 filas o más.
  - **Sin contador de clasificadas en el lote:** el porcentaje se cuenta desde la tabla.
  - **Evento movido a la Parte 5 (decisión del 9-dic-2026):** el worker de Python no puede publicar en el `EventBus` de Rails y todavía nadie escucha el evento. Se decide cómo avisar cuando Review lo necesite (RV-01).
- **Aceptación:** recargar el mismo lote no duplica filas; montos en `numeric`; toda fila queda clasificada o con su motivo de revisión.

### IN-06 · Progreso en vivo e historial · M
- La pantalla del lote recarga su Turbo Frame cada 2 s (Stimulus `progress`) solo mientras se procesa; el worker actualiza el avance.
- Aviso cuando la cabecera declara más registros que los que trae la hoja, con botón **Confirmar** que queda registrado (decisión del 7-dic-2026).
- **Historial de cargas** por mes: filas, % clasificado solo y estado.
- **Aceptación:** la barra avanza sin recargar; al terminar muestra el resumen de la carga.
- **Hecho (#60):** la pantalla sigue la sección "Carga" del demo.
  - **Una sola pantalla:** zona para arrastrar el Excel, el último lote con su barra y sus pasos, el resultado (KPIs) y el historial.
  - **Pasos:** Subida, Control, Limpieza y tipado, Clasificación y Carga. El worker los guarda en `import_batches.current_step`.
  - **Avance en vivo:** el controlador Stimulus `progress` pide cada 2 s `GET …/import_batches/:id/progress`, que responde un Turbo Stream con los pasos, el resultado y la fila del historial. Deja de preguntar cuando el lote termina.
  - **Aviso de cabecera:** cuando los registros declarados no coinciden con los leídos, el botón **Confirmar** guarda quién y cuándo (`ImportBatchPolicy#confirm_header?`).
  - **Componentes y consultas:** las estadísticas salen de `Ingestion::BatchStatsQuery`; los pasos, de `Ingestion::BatchProgress` (Presenter); el historial pagina por cursor con `Ingestion::BatchHistoryQuery`.


### IN-07 · Errores por fila y reintento · M
- Pantalla con errores por fila (paginada por cursor) y botón para reintentar un lote `failed` (`failed → queued`).
- **Aceptación:** reintentar no duplica datos; los errores muestran fila, columna y motivo.
- **Hecho (#61):** todo vive en la pantalla del lote; no hay pantalla nueva.
  - **Filas con errores:** tarjeta con fila del Excel, columna, motivo y descripción comercial; una fila con varios errores se lista junta. Pagina por cursor sobre `excel_row`, de 50 en 50 (`Ingestion::RowErrorsQuery`). La métrica "N filas con errores" del paso Limpieza y tipado lleva a esa tarjeta.
  - **Procesar de nuevo:** botón junto al estado, solo en lotes `failed` y para quien puede subir (`ImportBatchPolicy#retry?`). `Ingestion::RetryBatch` reutiliza `EnqueueBatch`; un lote que no falló no se reencola (`:not_failed`). El worker reemplaza las filas del lote al cargar, así que no se duplican.
  - **Motivo de la falla:** el resultado muestra el `last_error` del último trabajo fallido del lote.

---

## F4 · Records (lista completa)

### RE-01 · `Records::Filter` · M
- **Patrón:** Filter Object. Objeto validado (familia, rango de fechas, importador, proveedor, país, partida) que se serializa a la URL y se reutiliza en la descarga.
- **Aceptación:** filtros inválidos muestran errores sin consultar la base; ida y vuelta URL ↔ objeto sin pérdida.
- **Hecho (#78):** filtros por familia, desde/hasta, proveedor, país de origen y partida. **Sin filtro por importador:** el Excel real trae un solo RUC; se agrega cuando haya un segundo.

### RE-02 · `Records::SearchQuery` con cursor · M
- **Patrón:** Query Object. Paginación keyset de 50 filas, sin `OFFSET`; siempre por organización.
- **Aceptación:** con 1 millón de filas, la página 1 000 responde igual de rápido que la primera (verificado con `EXPLAIN`).
- **Hecho (#78):** orden por fecha (más reciente primero) e id; las filas sin fecha van al final, ordenadas como `'-infinity'`. El índice `(organization_id, COALESCE(declared_on, '-infinity') DESC, id DESC)` resuelve el orden y el cursor `(fecha, id) < (…)` como `Index Cond`, sin `Sort`: el test lo verifica con `EXPLAIN`. Sin benchmark de 1 millón de filas (el volumen real es de 3.750 filas en 3,5 años). Records lee la tabla con su propio modelo de solo lectura (`Records::Record`).

### RE-03 · Pantalla de la lista · M
- Tabla en un Turbo Frame que se filtra sin recargar; **Presenter** para montos y fechas.
- **Aceptación:** los filtros actualizan solo la tabla; los montos se ven con su moneda y el redondeo correcto.
- **Hecho (#79):** pantalla "Registros" en *Datos*. Los selectores y las fechas filtran al cambiar; proveedor y partida, con Enter (texto exacto, sin autocompletar). Los errores del filtro se listan arriba de la tabla, dentro del Turbo Frame. Records lee los nombres de las familias con la fachada `Catalog.family_labels`.

---

## F5 · Clasificación y revisión

Replanteada el 15-dic-2026 con el export reducido de Veritrade: con un catálogo nuevo, las reglas no clasifican casi nada (1.100 de 1.100 filas sin clasificar), y revisar fila por fila es inviable. La clasificación ahora **descubre grupos** de descripciones parecidas y la revisión decide **por grupo**. Reemplaza RV-01 a RV-04.

- **Ninguna fila se pierde:** cada una termina clasificada, sugerida o en revisión, con su método.
- **Orden de las estrategias:** memoria (decisiones de personas) → reglas → similitud → grupos. Lo decidido por una persona nunca lo pisa el proceso automático.
- **Python primero:** `scikit-learn` para agrupar; la IA queda como último recurso (etapa D, sin issue).
- **Niveles:** se mantienen tres (Segmento › Categoría › Subcategoría en la interfaz). Capacidad, material y marca son atributos de cada fila.

| Etapa | Issue | Historia | Tamaño |
| --- | --- | --- | --- |
| A | #89 | Limpieza y atributos: `N/A` como vacío, capacidad sin confundirla con peso, medidas ni códigos, nombres de los niveles | S |
| B | #90 | Agrupar lo que nadie clasificó: TF-IDF y clustering jerárquico coseno (umbral 0,80); compara con el catálogo antes de proponer una categoría nueva | L |
| C1 | #91 | Pantalla "Calidad y revisión" por grupo, ordenada por FOB; memoria por descripción; reclasificación (`reapply`) sin releer el Excel | L |
| C2 | #92 | Crear y renombrar categorías desde la revisión (por ID); marca "fuera de mercado" | M |
| C3 | #93 | Fusionar y separar grupos; reglas con aviso de impacto y bloqueo de palabras genéricas solas | M |
| C4 | #94 | Deshacer decisiones con su historial; medir la precisión con 200 filas etiquetadas (local) | M |
| D | — | Nombres de grupo con IA: solo si la precisión de C4 lo justifica | — |

- **Hecho (#90):** `catalog/grouping.py` agrupa las descripciones sin regla con `scikit-learn` (TF-IDF de 1 y 2 palabras y clustering jerárquico coseno, umbral 0,80) usando **solo el texto antes de la primera coma**. Con la descripción completa, marcas y modelos separaban productos iguales: con el Excel de prueba salían 415 grupos; así salen 250, y los 30 con más FOB cubren el 83 % del FOB. Cada fila guarda su grupo en `normalized_import_items.description_group`; método `group`; el grupo parecido a una subcategoría la asigna (≥ 0,90) o la sugiere (≥ 0,50, motivo `suggested`). **Recortes frente al issue:** sin tabla `description_groups` (basta la columna); se agrupa dentro de cada carga, no toda la empresa; umbrales como constantes con nombre, sin variables de entorno.
- **Pendiente de RV-01:** avisar que un lote terminó (`ingestion.batch_completed`). El lote lo cierra el worker de Python, que no puede publicar en el `EventBus` de Rails; #91 no lo necesitó (la pantalla lee los grupos pendientes al abrirse).
- **Hecho (#91):** pantalla "Calidad y revisión" (`/o/:slug/review`) con los grupos pendientes ordenados por FOB, su sugerencia y ejemplos; asignar un grupo guarda cada descripción en `description_decisions` (la memoria) y una fila auditable en `review_decisions`, y publica `review.decided`. El suscriptor encola un trabajo `reapply` (contrato `contracts/reapply.schema.json`) y el worker vuelve a clasificar todas las filas de la empresa sin releer los Excel, con la **memoria primero** (método `manual`) y los precios atípicos recalculados por lote. Con el Excel de prueba: 1100 filas en 0,4 s; decidir el grupo más grande clasifica sus 121 filas. **Recortes frente al issue:** una sola acción (asignar a una subcategoría existente; crearla se hace en su pantalla); sin paginación, atajos de teclado ni progreso en vivo; deshacer una decisión queda para después; las filas ambiguas no se agrupan y por eso aún no aparecen en la revisión.
- **Hecho (#97):** al agrupar, cada palabra se compara en una forma igual para el singular y el plural (`word_key`: "envases"/"envase", "contenedores"/"contenedor", "descartables"/"descartable") y las medidas escritas (`lts`, `gramos`, `onzas`…) se ignoran; el nombre del grupo usa la palabra original más frecuente. La descripción guardada no cambia. Con el Excel de prueba: 250 → 239 grupos; los 30 con más FOB cubren el 86 % (antes 83 %). Sin librerías de lenguaje: una regla simple, definida por los tests.
- **Hecho (#92):** en la página de un grupo, owner y admin **crean la subcategoría** ahí mismo (categoría, nombre con el del grupo para corregir, unidad) y el grupo queda asignado en una transacción; Review la crea por la fachada nueva `Catalog.create_family` (y `Catalog.family_form_options` para el formulario), sin tocar tablas de Catalog. Casilla **"Fuera de mercado"** al asignar: se guarda en `description_decisions.out_of_market` y en el historial, el worker la copia a `normalized_import_items.out_of_market` y Registros muestra la marca; la fila sigue con su subcategoría y su FOB. **Recortes frente al issue:** renombrar no tiene comando propio (la pantalla de Subcategorías ya lo hace y el ID no cambia; la revisión enlaza a ella); quitar la marca es deshacer la decisión (#94); el filtro por la marca llega con Exports (#80); un analyst asigna pero no crea subcategorías (la matriz del catálogo es de owner y admin).
- **Hecho (#99):** la lista de grupos pagina por cursor (FOB y nombre, 50 por página, sin `OFFSET`); los indicadores cuentan toda la cola. Barra de avance "N grupos decididos · Z % del FOB clasificado", número de grupos pendientes junto a "Calidad y revisión" en el menú (fachada `Review.pending_groups_count`) y tarjeta de solo lectura con las 20 últimas decisiones. **Recortes frente al issue:** el avance mide el FOB clasificado de la empresa y cuenta las decisiones, en vez de "X de Y grupos" (al reclasificar, el worker borra el grupo de las filas decididas y no se puede reconstruir sin cambiar el esquema); el historial no muestra FOB porque `review_decisions` no lo guarda.
- **Hecho (#93):** en la lista de grupos se marcan dos o más y se **fusionan** en una subcategoría (`Review.merge_groups`, todo o nada, una decisión por grupo y una sola reclasificación). En la página del grupo cada descripción tiene su casilla: desmarcar algunas **separa** el grupo (solo las marcadas se asignan, el resto sigue pendiente). **Guardar como regla** (owner y admin): primero muestra cuántas filas y cuánto FOB cambiarían (`Review::RuleImpactQuery`, mismas palabras que el worker; con el Excel de prueba coincide fila por fila con Python en 6 reglas), y al confirmar `Catalog.add_rule` la guarda y publica `catalog.rule_added`, que encola la reclasificación. Una regla de una sola palabra genérica (`caja`, `envase`, `contenedor`…, constante `GENERIC_WORDS`) se rechaza también en la pantalla de Reglas. **Recortes frente al issue:** sin registro de comandos (`AssignFamily` separa con la lista de descripciones; `MergeGroups` reúsa `AssignFamily`); el aviso no cuenta lo que el worker sume por similitud (plurales); crear una regla desde la pantalla de Reglas aún no reclasifica.
- **Hecho (#94):** cada fila del **Historial** (antes "Últimas decisiones") tiene **Deshacer** (analyst o más): `Review.revert` borra de la memoria las descripciones que guardó esa decisión (`description_decisions.review_decision_id`), marca `reverted_at` y `reverted_by` en `review_decisions` y publica `review.reverted`, que encola la reclasificación. Las filas vuelven a la cola, la marca fuera de mercado se va con la memoria y las cargas siguientes ya no la aplican; volver a asignar es otra decisión. La precisión se mide en local con `uv run python -m qhahua_etl.catalog.accuracy --organization <slug> etiquetas.csv` (CSV `descripcion,subcategoria`): por filas y por FOB, en total y por método. **Recortes frente al issue:** sin pantalla de historial aparte (la tarjeta muestra usuario, fecha, grupo, subcategoría y estado; el valor anterior siempre es "pendiente"); deshacer no borra reglas (se borran en su pantalla); las decisiones anteriores a #94 no se pueden deshacer (su memoria no apunta a la decisión); módulo con `python -m` en vez de `pipeline/scripts/` para que lo revisen mypy y ruff.
- **Hecho (#109):** botón **No clasificar** en la página del grupo (analyst o más; respeta las descripciones marcadas y funciona aunque el catálogo esté vacío). `Review.dismiss` guarda la memoria y la decisión **sin subcategoría** (`product_family_id` pasa a permitir vacío; no hay columnas nuevas) y publica `review.decided`. El worker lo reconoce (`Dismissed` en `MemoryStrategy`): deja la fila sin subcategoría, con método `manual` y sin grupo, así que no vuelve a la cola. El historial lo muestra como "No clasificar" y se deshace igual que una asignación. La barra de avance lo cuenta como revisado, no como clasificado. En **Registros**, filtro **Clasificación** (Todas, Clasificadas, Sin clasificar) en `Records::Filter`, Rails y Python, con dos casos nuevos en `contracts/fixtures/records_filter.json`; la descarga a Excel lo respeta.
- **Datos reales:** el Excel de prueba no va al repo (es público). Las pruebas con ese archivo se corren en local; el CI usa archivos inventados.

---

## F6 · Exports (descarga de Excel)

En GitHub: #80 (EX-01 a EX-03). **Se hace después de #92**, para que el Excel salga con segmento, categoría y subcategoría, el método de clasificación y la marca de fuera de mercado.

### EX-01 · Pedido de exportación · M
- **Patrón:** Command asíncrono. `Exports.request(kind:, filter:)` crea `export_requests` en `queued` y un `pipeline_jobs` de tipo `export`.
- **Aceptación:** la pantalla muestra "Preparando tu archivo" al instante.

### EX-02 · Exportaciones con Template Method · M
- **Patrón:** Template Method. `BaseExport` (Ruby y Python) define el proceso; `RecordsExport` y `MarketShareExport` definen columnas y consulta.
- Python genera el `.xlsx` con Polars y lo sube a R2. Si supera 1 048 576 filas, ofrece CSV.
- **Aceptación:** el Excel respeta exactamente el filtro de la pantalla; una exportación nueva es solo una subclase.

### EX-03 · Aviso y enlace firmado · S
- Turbo Stream con enlace firmado de 24 h y correo (decisión D3).
- **Aceptación:** el enlace caduca a las 24 h; solo lo usa la organización dueña.

- **Hecho (#80):** botón "Descargar Excel" en Registros con el filtro que se está viendo. `Exports.request(organization:, user:, filter:)` valida con `Records::Filter`, crea `export_requests` en `queued` con el filtro y la clave del archivo, y encola un trabajo `export` con la fachada nueva `Ingestion.enqueue_job` (pipeline_jobs sigue siendo de Ingestion). El payload (`contracts/export.schema.json`) solo lleva empresa y pedido: el worker lee el filtro del pedido. El handler `export` de Python aplica el mismo filtro en SQL, arma el `.xlsx` con Polars (`xlsxwriter`) con 14 columnas en español (segmento, categoría, subcategoría, método de clasificación y fuera de mercado incluidos; montos numéricos con formato `#,##0.00`) y lo guarda con `FileStore.store` en la carpeta de Active Storage. La pantalla muestra "Preparando tu archivo…" al instante y pregunta el avance cada 2 s (Stimulus `progress`). La descarga pasa por Rails (`ExportRequestPolicy#download?`: misma empresa y menos de 24 h) y redirige a una URL firmada de Active Storage de 5 minutos, que sirve igual en disco y en R2. **Mismo filtro en Ruby y Python:** `contracts/fixtures/records_filter.json` (8 casos) se prueba en los dos lados. Nuevo filtro **"Ocultar fuera de mercado"** (pendiente de #92). Con el Excel de prueba: 1.100 filas y el mismo FOB total que la pantalla. **Recortes:** sin `BaseExport` (una sola exportación), sin CSV para archivos enormes, sin correo; R2 desde Python va con el despliegue (TR-04).

---

## F7 · Analytics (gráficos y simulador)

### AN-01 · Vistas materializadas · M
- `mv_family_month_prices` (p25, p50 y p75 de FOB por familia y mes) y `mv_importer_month`.
- Suscriptor de `ingestion.batch_completed` que refresca las vistas (`CONCURRENTLY`) y sube `data_version`.
- **Aceptación:** los datos del gráfico coinciden con un cálculo manual sobre una muestra.

### AN-02 · Query Objects y ChartBuilder · M
- **Patrones:** Query Object (uno por pregunta: precio FOB en el tiempo, participación por importador, proveedores nuevos) + Builder (`ChartBuilder` arma el JSON para Chart.js).
- **Aceptación:** un gráfico nuevo = una query más su entrada en el builder.

### AN-03 · Dashboard con caché · M
- **Patrón:** Cache-aside. Solid Cache con clave `[org, data_version, filtro]`; Turbo Frame y Stimulus `chart` (decisión D6).
- **Aceptación:** la segunda carga sale de la caché; una carga nueva de datos la invalida.

### AN-04 · Descargar gráfico como PNG · S
- `chart.toBase64Image()` desde el controlador Stimulus, sin servidor ni cola.
- **Aceptación:** la imagen descargada coincide con lo que se ve en pantalla.

### AN-05 · Simulador de costo puesto "desde importación" · L
- **Patrón:** Strategy por régimen aduanero. FOB → costo puesto → precio mínimo de venta para un margen objetivo; escenarios guardados en `landed_cost_scenarios`.
- **Aceptación:** resultados verificados contra un cálculo de referencia hecho a mano; todo en `Money`.

---

## Transversales

| ID | Historia | Tamaño |
| --- | --- | --- |
| TR-01 | Test de aislamiento entre organizaciones para cada recurso nuevo (se amplía en cada historia) | continuo |
| TR-02 | Datos de ejemplo (`db/seeds.rb`) con una organización, usuarios por rol y un Excel de muestra anonimizado | S |
| TR-03 | Logs estructurados en el worker Python (lote, etapa, duración) | S |
| TR-04 | Despliegue con Kamal: imagen de Rails e imagen del worker Python | L |

---

## Cómo trabajar esta epic

1. Resolver las decisiones abiertas de la fase antes de empezarla.
2. Una historia = una rama = un PR, con el número del issue en el nombre de la rama (`feat/14-empresas-y-membresias`).
3. Claude implementa en el árbol de trabajo y cierra con `/cerrar-tarea`; la persona revisa, commitea y abre el PR; la otra persona aprueba.
4. Al cerrar una fase, revisar si el diseño sigue vigente y actualizar esta epic.
