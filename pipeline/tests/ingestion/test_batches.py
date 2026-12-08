from datetime import date

import pytest

from qhahua_etl.ingestion.batches import PostgresBatchRepository, Step
from qhahua_etl.ingestion.veritrade import ReadSummary
from tests.conftest import Connection, add_batch, add_organization

SUMMARY = ReadSummary(
    period_from=date(2023, 1, 1),
    period_to=date(2026, 11, 30),
    declared_rows=3750,
    rows_read=3749,
    rows_with_errors=2,
)


def status_of(db: Connection, batch_id: int) -> str:
    row = db.execute(
        "SELECT status FROM import_batches WHERE id = %s", (batch_id,)
    ).fetchone()
    assert row is not None
    return str(row[0])


@pytest.mark.parametrize("status", ["queued", "processing"])
def test_start_moves_a_queued_or_retried_batch_to_processing(
    db: Connection, status: str
) -> None:
    organization_id = add_organization(db, "Andes Hogar")
    batch_id = add_batch(db, organization_id, status=status)

    assert PostgresBatchRepository(db).start(organization_id, batch_id) is True
    assert status_of(db, batch_id) == "processing"


@pytest.mark.parametrize("status", ["pending", "completed", "failed"])
def test_start_refuses_other_statuses(db: Connection, status: str) -> None:
    organization_id = add_organization(db, "Andes Hogar")
    batch_id = add_batch(db, organization_id, status=status)

    assert PostgresBatchRepository(db).start(organization_id, batch_id) is False
    assert status_of(db, batch_id) == status


def step_of(db: Connection, batch_id: int) -> str | None:
    row = db.execute(
        "SELECT current_step FROM import_batches WHERE id = %s", (batch_id,)
    ).fetchone()
    assert row is not None
    return None if row[0] is None else str(row[0])


def test_start_begins_at_the_check_step(db: Connection) -> None:
    organization_id = add_organization(db, "Andes Hogar")
    batch_id = add_batch(db, organization_id)

    PostgresBatchRepository(db).start(organization_id, batch_id)

    assert step_of(db, batch_id) == "check"


def test_advance_records_the_step_of_a_batch_in_processing(db: Connection) -> None:
    organization_id = add_organization(db, "Andes Hogar")
    processing = add_batch(db, organization_id, status="processing")
    completed = add_batch(db, organization_id, status="completed")
    repository = PostgresBatchRepository(db)

    repository.advance(organization_id, processing, Step.CLASSIFY)
    repository.advance(organization_id, completed, Step.CLASSIFY)

    assert step_of(db, processing) == "classify"
    assert step_of(db, completed) is None


def test_complete_saves_the_summary(db: Connection) -> None:
    organization_id = add_organization(db, "Andes Hogar")
    batch_id = add_batch(db, organization_id, status="processing")

    PostgresBatchRepository(db).complete(organization_id, batch_id, SUMMARY)

    row = db.execute(
        "SELECT status, period_from, period_to, declared_rows, rows_read,"
        " rows_with_errors FROM import_batches WHERE id = %s",
        (batch_id,),
    ).fetchone()
    assert row == ("completed", date(2023, 1, 1), date(2026, 11, 30), 3750, 3749, 2)


def test_fail_only_touches_a_batch_in_processing(db: Connection) -> None:
    organization_id = add_organization(db, "Andes Hogar")
    processing = add_batch(db, organization_id, status="processing")
    completed = add_batch(db, organization_id, status="completed")
    repository = PostgresBatchRepository(db)

    repository.fail(organization_id, processing)
    repository.fail(organization_id, completed)

    assert status_of(db, processing) == "failed"
    assert status_of(db, completed) == "completed"


def test_never_touches_a_batch_of_another_organization(db: Connection) -> None:
    owner = add_organization(db, "Andes Hogar")
    other = add_organization(db, "Pacifico Menaje")
    batch_id = add_batch(db, owner, status="queued")
    repository = PostgresBatchRepository(db)

    assert repository.start(other, batch_id) is False
    repository.advance(other, batch_id, Step.LOAD)
    repository.complete(other, batch_id, SUMMARY)
    repository.fail(other, batch_id)

    assert status_of(db, batch_id) == "queued"
