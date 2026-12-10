"""Cola de trabajos en la tabla pipeline_jobs (la crea Rails).

Rails inserta los trabajos y avisa con pg_notify; el worker los toma de a uno
con FOR UPDATE SKIP LOCKED, así dos workers nunca toman el mismo.
"""

from collections.abc import Collection
from dataclasses import dataclass
from datetime import timedelta
from typing import Any, Protocol

import psycopg
from psycopg.rows import TupleRow, class_row


@dataclass(frozen=True, slots=True)
class Job:
    id: int
    organization_id: int
    kind: str
    payload: Any
    # Intentos ya hechos, contando el que está en curso.
    attempts: int


class JobQueue(Protocol):
    def claim(self, kinds: Collection[str]) -> Job | None:
        """Toma el próximo trabajo pendiente de esos tipos, o None si no hay."""
        ...

    def complete(self, job: Job) -> None: ...

    def retry_later(self, job: Job, error: str, delay: timedelta) -> None: ...

    def fail(self, job: Job, error: str, *, retryable: bool = False) -> None:
        """Falla definitiva. retryable: procesarlo de nuevo podría funcionar."""
        ...


CLAIM_SQL = """
UPDATE pipeline_jobs
   SET status = 'running', attempts = attempts + 1,
       started_at = now(), updated_at = now()
 WHERE id = (
   SELECT id FROM pipeline_jobs
    WHERE status = 'pending' AND run_after <= now() AND kind = ANY(%(kinds)s)
    ORDER BY run_after, id
    FOR UPDATE SKIP LOCKED
    LIMIT 1
 )
RETURNING id, organization_id, kind, payload, attempts
"""

COMPLETE_SQL = """
UPDATE pipeline_jobs
   SET status = 'completed', last_error = NULL,
       finished_at = now(), updated_at = now()
 WHERE id = %(id)s
"""

RETRY_SQL = """
UPDATE pipeline_jobs
   SET status = 'pending', last_error = %(error)s,
       run_after = now() + %(delay)s, updated_at = now()
 WHERE id = %(id)s
"""

FAIL_SQL = """
UPDATE pipeline_jobs
   SET status = 'failed', last_error = %(error)s, retryable = %(retryable)s,
       finished_at = now(), updated_at = now()
 WHERE id = %(id)s
"""


class PostgresJobQueue:
    def __init__(self, connection: psycopg.Connection[TupleRow]) -> None:
        self._connection = connection

    def claim(self, kinds: Collection[str]) -> Job | None:
        if not kinds:
            return None
        with self._connection.cursor(row_factory=class_row(Job)) as cursor:
            cursor.execute(CLAIM_SQL, {"kinds": list(kinds)})
            return cursor.fetchone()

    def complete(self, job: Job) -> None:
        self._connection.execute(COMPLETE_SQL, {"id": job.id})

    def retry_later(self, job: Job, error: str, delay: timedelta) -> None:
        self._connection.execute(
            RETRY_SQL, {"id": job.id, "error": error, "delay": delay}
        )

    def fail(self, job: Job, error: str, *, retryable: bool = False) -> None:
        self._connection.execute(
            FAIL_SQL, {"id": job.id, "error": error, "retryable": retryable}
        )
