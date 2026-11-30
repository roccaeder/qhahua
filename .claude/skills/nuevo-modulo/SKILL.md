---
name: nuevo-modulo
description: Guía para agregar un módulo de negocio nuevo a Qhahua (por ejemplo, Precios retail o Ventas del ERP) o el primer código de uno de los módulos del diseño (Identity, Catalog, Ingestion, Records, Review, Exports, Analytics), respetando fachadas, eventos, multiempresa y la estructura de carpetas. Úsala cuando la tarea cree un namespace nuevo o su fachada.
---

# Nuevo módulo

Antes de escribir código, confirma con la persona: nombre del módulo, qué tablas **escribe**, qué lee de otros módulos y qué eventos publica o escucha. Si eso no está en la epic ni en `CLAUDE.md`, **pregunta**.

## Pasos

1. **Namespace en cada carpeta**, solo las que el módulo necesita:
   `app/models/<modulo>/`, `app/services/<modulo>/`, `app/queries/<modulo>/`, `app/controllers/<modulo>/`, `app/views/<modulo>/`, `app/jobs/<modulo>/`.
2. **Fachada** en `app/services/<modulo>.rb`: un `module` con métodos de clase pequeños que devuelven `Result`. Es lo único que otros módulos pueden llamar.
3. **Tablas:** todas con `organization_id` (índice + FK). Modelos con `include OrganizationScoped`. Nombre de clase con namespace (`RetailPrices::Benchmark`) y `self.table_name` si la tabla conserva el nombre del diseño.
4. **Autorización:** una Policy por recurso en `app/policies/`, con los roles owner, admin, analyst y viewer.
5. **Aislamiento:** agrega el recurso al test de aislamiento entre organizaciones.
6. **Eventos:** publica con `EventBus.publish("<modulo>.<hecho_en_pasado>", payload)`. Para reaccionar a otro módulo, suscríbete en `config/initializers/event_subscriptions.rb` y encola un job: nunca hagas trabajo pesado dentro del suscriptor.
7. **Trabajo pesado:** si hace falta Python, agrega un `kind` nuevo a `pipeline_jobs`, su contrato JSON Schema en `contracts/` y su handler en `pipeline/src/qhahua_etl/<modulo>/`. No toques los handlers existentes.
8. **Descargas y gráficos:** para exponer datos en Excel, crea una subclase de `Exports::BaseExport`; para gráficos, un Query Object y su entrada en `Analytics::ChartBuilder`.
9. **Tests:** fachada, servicios, policies, queries y el test de aislamiento.
10. **Documentación:** agrega el módulo a la tabla de módulos de `CLAUDE.md` y, si cambia la instalación, al README.

## Prohibido

- Escribir en tablas de otro módulo o usar sus modelos internos para escribir.
- Que un módulo de negocio dependa de `Analytics`, `Exports` o `Review`.
- Consultas sin `organization_id`.

Al terminar, ejecuta `/cerrar-tarea`.
