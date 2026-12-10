import os
from collections.abc import Iterator

import psycopg
import pytest
from psycopg.rows import TupleRow

from qhahua_etl.shared.database import connect
from qhahua_etl.shared.job_queue import PostgresJobQueue
from tests.conftest import DEFAULT_TEST_DATABASE_URL, add_job, add_organization

Connection = psycopg.Connection[TupleRow]

# Una zona distinta de UTC, como la de una Mac en Perú.
SYSTEM_TIMEZONE = "America/Lima"
# Lo que Rails guarda como "ahora": la hora UTC, sin zona.
RAILS_NOW = "(now() AT TIME ZONE 'UTC')"


@pytest.fixture
def worker_connection(monkeypatch: pytest.MonkeyPatch) -> Iterator[Connection]:
    """Conexión del worker en un sistema fuera de UTC; no deja datos."""
    monkeypatch.setenv("PGTZ", SYSTEM_TIMEZONE)
    url = os.environ.get("ETL_TEST_DATABASE_URL", DEFAULT_TEST_DATABASE_URL)
    with connect(url) as connection, connection.transaction(force_rollback=True):
        yield connection


def test_session_uses_utc_whatever_the_system_timezone(
    worker_connection: Connection,
) -> None:
    row = worker_connection.execute("SHOW TimeZone").fetchone()

    assert row == ("UTC",)


def test_claims_a_job_queued_by_rails_right_away(
    worker_connection: Connection,
) -> None:
    organization = add_organization(worker_connection, "Andes Zona Horaria")
    job_id = add_job(worker_connection, organization, run_after=RAILS_NOW)

    job = PostgresJobQueue(worker_connection).claim(["ingest"])

    assert job is not None
    assert job.id == job_id
