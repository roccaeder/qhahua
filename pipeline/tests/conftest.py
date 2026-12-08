import os
from collections.abc import Iterator

import psycopg
import pytest
from psycopg.rows import TupleRow
from psycopg.types.json import Jsonb

from tests.catalog_seed import CatalogSeed

Connection = psycopg.Connection[TupleRow]

# La base de test de Rails: sus tablas las crea `bin/rails db:test:prepare`.
DEFAULT_TEST_DATABASE_URL = "postgresql:///qhahua_test"


@pytest.fixture
def db() -> Iterator[psycopg.Connection[TupleRow]]:
    """Conexión cuya transacción se deshace al final: el test no deja datos."""
    url = os.environ.get("ETL_TEST_DATABASE_URL", DEFAULT_TEST_DATABASE_URL)
    with psycopg.connect(url) as connection:
        try:
            yield connection
        finally:
            connection.rollback()


def add_organization(db: Connection, name: str) -> int:
    row = db.execute(
        "INSERT INTO organizations (name, slug, created_at, updated_at)"
        " VALUES (%s, %s, now(), now()) RETURNING id",
        (name, name.lower().replace(" ", "-")),
    ).fetchone()
    assert row is not None
    return int(row[0])


def add_batch(db: Connection, organization_id: int, status: str = "queued") -> int:
    """Inserta un lote como lo haría Rails, con un usuario que lo subió."""
    user = db.execute(
        "INSERT INTO users (email_address, password_digest, created_at, updated_at)"
        " VALUES ('carga-' || gen_random_uuid() || '@example.com', 'x', now(), now())"
        " RETURNING id"
    ).fetchone()
    assert user is not None
    row = db.execute(
        "INSERT INTO import_batches (organization_id, uploaded_by_id, status,"
        " file_checksum, created_at, updated_at)"
        " VALUES (%s, %s, %s, gen_random_uuid()::text, now(), now()) RETURNING id",
        (organization_id, user[0], status),
    ).fetchone()
    assert row is not None
    return int(row[0])


def add_job(
    db: Connection,
    organization_id: int,
    kind: str = "ingest",
    run_after: str = "now()",
    status: str = "pending",
    payload: object = None,
) -> int:
    """Inserta un trabajo como lo haría Rails."""
    payload = {"schema_version": 1} if payload is None else payload
    row = db.execute(
        "INSERT INTO pipeline_jobs"
        " (organization_id, kind, status, payload, run_after, created_at, updated_at)"
        f" VALUES (%s, %s, %s, %s, {run_after}, now(), now()) RETURNING id",
        (organization_id, kind, status, Jsonb(payload)),
    ).fetchone()
    assert row is not None
    return int(row[0])


@pytest.fixture
def committed() -> Iterator[tuple[Connection, Connection, int]]:
    """Dos workers con conexiones propias sobre datos confirmados."""
    url = os.environ.get("ETL_TEST_DATABASE_URL", DEFAULT_TEST_DATABASE_URL)
    with (
        psycopg.connect(url, autocommit=True) as worker_a,
        psycopg.connect(url, autocommit=True) as worker_b,
    ):
        organization_id = add_organization(worker_a, "Andes Concurrencia")
        try:
            yield worker_a, worker_b, organization_id
        finally:
            worker_a.execute(
                "DELETE FROM pipeline_jobs WHERE organization_id = %s",
                (organization_id,),
            )
            worker_a.execute(
                "DELETE FROM normalized_import_items WHERE organization_id = %s",
                (organization_id,),
            )
            worker_a.execute(
                "DELETE FROM import_batches WHERE organization_id = %s",
                (organization_id,),
            )
            worker_a.execute(
                "DELETE FROM users WHERE email_address LIKE 'carga-%@example.com'"
                " AND NOT EXISTS (SELECT 1 FROM import_batches"
                " WHERE uploaded_by_id = users.id)"
            )
            worker_a.execute(
                "DELETE FROM organizations WHERE id = %s", (organization_id,)
            )


@pytest.fixture
def seed(db: Connection) -> CatalogSeed:
    return CatalogSeed(db)
