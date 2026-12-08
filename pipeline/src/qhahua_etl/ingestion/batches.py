"""Estado del lote (import_batches, la tabla la crea Rails).

Rails y el worker tocan el mismo lote: cada cambio es un UPDATE condicionado al
estado actual (igual que ImportBatch#transition_to), así nunca se pisa un estado
más nuevo. Toda consulta filtra por organization_id.
"""

from enum import StrEnum
from typing import Protocol

import psycopg
from psycopg.rows import TupleRow

from qhahua_etl.ingestion.veritrade import ReadSummary


class Step(StrEnum):
    """Pasos del worker que la pantalla de carga muestra (current_step)."""

    CHECK = "check"
    CLEAN = "clean"
    CLASSIFY = "classify"
    LOAD = "load"


class BatchRepository(Protocol):
    def start(self, organization_id: int, batch_id: int) -> bool:
        """Pasa el lote a processing, en el paso CHECK. False si no estaba en
        cola ni procesándose."""
        ...

    def advance(self, organization_id: int, batch_id: int, step: Step) -> None: ...

    def complete(
        self, organization_id: int, batch_id: int, summary: ReadSummary
    ) -> None: ...

    def fail(self, organization_id: int, batch_id: int) -> None: ...


# processing también vale: en un reintento, el lote quedó así del intento anterior.
START_SQL = """
UPDATE import_batches
   SET status = 'processing', current_step = 'check', updated_at = now()
 WHERE id = %(batch_id)s AND organization_id = %(organization_id)s
   AND status IN ('queued', 'processing')
RETURNING id
"""

ADVANCE_SQL = """
UPDATE import_batches
   SET current_step = %(step)s, updated_at = now()
 WHERE id = %(batch_id)s AND organization_id = %(organization_id)s
   AND status = 'processing'
"""

COMPLETE_SQL = """
UPDATE import_batches
   SET status = 'completed',
       period_from = %(period_from)s, period_to = %(period_to)s,
       declared_rows = %(declared_rows)s, rows_read = %(rows_read)s,
       rows_with_errors = %(rows_with_errors)s, updated_at = now()
 WHERE id = %(batch_id)s AND organization_id = %(organization_id)s
   AND status = 'processing'
"""

FAIL_SQL = """
UPDATE import_batches
   SET status = 'failed', updated_at = now()
 WHERE id = %(batch_id)s AND organization_id = %(organization_id)s
   AND status = 'processing'
"""


class PostgresBatchRepository:
    def __init__(self, connection: psycopg.Connection[TupleRow]) -> None:
        self._connection = connection

    def start(self, organization_id: int, batch_id: int) -> bool:
        row = self._connection.execute(
            START_SQL, {"organization_id": organization_id, "batch_id": batch_id}
        ).fetchone()
        return row is not None

    def advance(self, organization_id: int, batch_id: int, step: Step) -> None:
        self._connection.execute(
            ADVANCE_SQL,
            {"organization_id": organization_id, "batch_id": batch_id, "step": step},
        )

    def complete(
        self, organization_id: int, batch_id: int, summary: ReadSummary
    ) -> None:
        self._connection.execute(
            COMPLETE_SQL,
            {
                "organization_id": organization_id,
                "batch_id": batch_id,
                "period_from": summary.period_from,
                "period_to": summary.period_to,
                "declared_rows": summary.declared_rows,
                "rows_read": summary.rows_read,
                "rows_with_errors": summary.rows_with_errors,
            },
        )

    def fail(self, organization_id: int, batch_id: int) -> None:
        self._connection.execute(
            FAIL_SQL, {"organization_id": organization_id, "batch_id": batch_id}
        )
