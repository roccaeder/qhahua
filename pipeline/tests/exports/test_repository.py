from psycopg.types.json import Jsonb

from qhahua_etl.exports.repository import ExportRequest, PostgresExportRequestRepository
from tests.catalog_seed import CatalogSeed
from tests.conftest import Connection


def add_request(db: Connection, organization_id: int, status: str = "queued") -> int:
    """Inserta un pedido como lo haría Rails."""
    user = db.execute(
        "INSERT INTO users (email_address, password_digest, created_at, updated_at)"
        " VALUES ('descarga-' || gen_random_uuid() || '@example.com', 'x',"
        " now(), now())"
        " RETURNING id"
    ).fetchone()
    assert user is not None
    row = db.execute(
        "INSERT INTO export_requests (organization_id, requested_by_id, status, filter,"
        " file_key, created_at, updated_at)"
        " VALUES (%s, %s, %s, %s, gen_random_uuid()::text, now(), now()) RETURNING id",
        (organization_id, user[0], status, Jsonb({"country": "CHINA"})),
    ).fetchone()
    assert row is not None
    return int(row[0])


def status_of(db: Connection, request_id: int) -> tuple[object, ...] | None:
    return db.execute(
        "SELECT status, row_count, completed_at IS NOT NULL FROM export_requests"
        " WHERE id = %s",
        (request_id,),
    ).fetchone()


def test_starting_reads_the_filter_and_moves_to_processing(
    db: Connection, seed: CatalogSeed
) -> None:
    organization_id = seed.organization("Andes Hogar")
    request_id = add_request(db, organization_id)

    request = PostgresExportRequestRepository(db).start(organization_id, request_id)

    assert isinstance(request, ExportRequest)
    assert request.filter == {"country": "CHINA"}
    assert status_of(db, request_id) == ("processing", None, False)


def test_a_request_not_queued_or_of_another_organization_is_not_started(
    db: Connection, seed: CatalogSeed
) -> None:
    owner = seed.organization("Andes Hogar")
    other = seed.organization("Pacifico Menaje")
    done = add_request(db, owner, status="completed")
    foreign = add_request(db, other)
    repository = PostgresExportRequestRepository(db)

    assert repository.start(owner, done) is None
    assert repository.start(owner, foreign) is None
    assert status_of(db, foreign) == ("queued", None, False)


def test_completing_and_failing(db: Connection, seed: CatalogSeed) -> None:
    organization_id = seed.organization("Andes Hogar")
    completed, failed = (
        add_request(db, organization_id),
        add_request(db, organization_id),
    )
    repository = PostgresExportRequestRepository(db)

    repository.complete(organization_id, completed, 42)
    repository.fail(organization_id, failed)

    assert status_of(db, completed) == ("completed", 42, True)
    assert status_of(db, failed) == ("failed", None, False)
