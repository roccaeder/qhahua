---
name: cerrar-tarea
description: Cierra una tarea de código en Qhahua sin tocar git. Verifica (tests, lint, tipos), revisa el diff contra SOLID, Clean Code y la regla de dependencias entre módulos, y entrega a la persona un resumen con la rama y el mensaje de commit propuestos para que ella los ejecute. Úsala siempre al terminar cualquier cambio de código, o cuando la persona pida "cerrar", "preparar el commit" o "qué commiteo".
---

# Cerrar tarea

La persona revisa y commitea **manualmente**. Tu trabajo es dejarle todo listo y avisarle. **Nunca** ejecutes `git add`, `commit`, `push`, `switch -c`, `checkout -b` ni `branch` (están bloqueados).

## 1. Ver qué cambió

```bash
git status --short
git diff --stat
git diff
```

Incluye los archivos nuevos (`??`). Si hay cambios que no son de esta tarea, sepáralos en el resumen y no los incluyas en el commit propuesto.

## 2. Verificar

Corre solo lo que aplica a lo que cambió, y anota el resultado real de cada uno:

| Si cambió… | Corre |
| --- | --- |
| Ruby / Rails | `bin/rubocop` y `bin/rails test` (y `bin/brakeman --no-pager -q` si tocaste controladores, vistas o SQL) |
| `Gemfile` | `bin/bundler-audit` |
| Migraciones | `bin/rails db:migrate` y revisa el diff de `db/schema.rb` |
| Python | `cd pipeline && uv run ruff check . && uv run ruff format --check . && uv run mypy src && uv run pytest` |

Si algo falla, **arréglalo o repórtalo**. No digas que pasó si no lo corriste.

## 3. Revisar el diseño

Recorre el diff con esta lista y corrige lo que encuentres antes de entregar:

- **Regla de dependencias:** ¿algún módulo usa modelos internos de otro o escribe en sus tablas? Debe usar la fachada o un evento.
- **Multiempresa:** ¿toda consulta nueva filtra por `organization_id` / `Current.organization`? ¿El recurso está en el test de aislamiento?
- **SOLID:** controladores delgados; una responsabilidad por clase; extensión por clases nuevas y no por `case` crecientes; dependencias inyectables.
- **Clean Code:** nombres claros, métodos cortos, sin números mágicos, sin código muerto o comentado.
- **Patrones:** ¿se usó el patrón que indica `CLAUDE.md` para este caso? ¿Se agregó un patrón sin una variación real que lo justifique?
- **Reglas duras:** sin `Float` para dinero, sin `OFFSET`, migraciones reversibles con índices.
- **Tests:** cada servicio, comando, query y política nuevos tienen test.

## 4. Proponer rama y commit

- **Rama:** `<tipo>/<numero-issue>-<descripcion-corta>`, en minúsculas y con guiones. Tipos: `feat`, `fix`, `refactor`, `chore`, `docs`, `test`, `deps`. Ejemplo: `feat/14-empresas-y-membresias`.
- **Mensaje:** primera línea en español, en tercera persona del presente, ≤ 72 caracteres, sin punto final (por ejemplo, "Agrega empresas y membresías con roles"). Cuerpo opcional que explica **por qué**. Al final, `Closes #<numero>` si el commit termina el issue, o `Refs #<numero>` si es un avance parcial. **Sin** `Co-Authored-By` ni atribución a Claude.
- Si el cambio es grande, propón dividirlo en varios commits y di qué archivos van en cada uno.

## 5. Avisar a la persona

Termina con este formato, en español:

```markdown
## Listo para revisar: <título corto>

**Qué hice:** <2–4 líneas>

**Archivos:**
- `ruta` — qué cambió

**Verificación:** <cada comando y su resultado real>

**Decisiones de diseño:** <patrón usado y por qué; alternativas descartadas>

**Pendiente o dudas:** <lo que falta o necesita tu decisión; "nada" si no hay>

**Para guardarlo:**
​```bash
git switch -c <rama>
git add <archivos>
git commit -m "<mensaje>"
git push -u origin <rama>
gh pr create --fill
​```
```

Si la sesión ofrece notificaciones push y la tarea tardó, envía también un aviso corto: "Tarea lista para revisar: <título>".
