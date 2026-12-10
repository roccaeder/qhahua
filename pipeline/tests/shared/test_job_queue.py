from datetime import timedelta

import psycopg
import pytest
from psycopg.rows import TupleRow

from qhahua_etl.shared.job_queue import JobQueue, PostgresJobQueue
from tests.conftest import add_job, add_organization

Connection = psycopg.Connection[TupleRow]


def job_row(db: Connection, job_id: int) -> tuple[object, ...]:
    row = db.execute(
        "SELECT status, attempts, last_error, run_after > now(),"
        " started_at IS NOT NULL, finished_at IS NOT NULL"
        " FROM pipeline_jobs WHERE id = %s",
        (job_id,),
    ).fetchone()
    assert row is not None
    return tuple(row)


@pytest.fixture
def organization(db: Connection) -> int:
    return add_organization(db, "Andes Cola")


def test_claims_the_oldest_pending_job_and_marks_it_running(
    db: Connection, organization: int
) -> None:
    first = add_job(db, organization)
    add_job(db, organization)

    job = PostgresJobQueue(db).claim(["ingest"])

    assert job is not None
    assert (job.id, job.organization_id, job.kind) == (first, organization, "ingest")
    assert job.payload == {"schema_version": 1}
    assert job.attempts == 1
    assert job_row(db, first)[:2] == ("running", 1)


def test_skips_other_kinds_future_retries_and_finished_jobs(
    db: Connection, organization: int
) -> None:
    add_job(db, organization, kind="export")
    add_job(db, organization, run_after="now() + interval '1 hour'")
    add_job(db, organization, status="failed")

    assert PostgresJobQueue(db).claim(["ingest"]) is None


def test_claims_nothing_without_kinds(db: Connection, organization: int) -> None:
    add_job(db, organization)

    assert PostgresJobQueue(db).claim([]) is None


def test_complete_retry_and_fail_record_the_outcome(
    db: Connection, organization: int
) -> None:
    queue = PostgresJobQueue(db)
    done, retried, failed = (add_job(db, organization) for _ in range(3))
    jobs = [queue.claim(["ingest"]) for _ in range(3)]
    assert [job.id for job in jobs if job] == [done, retried, failed]
    first, second, third = jobs
    assert first and second and third

    queue.complete(first)
    queue.retry_later(second, "R2 no responde", timedelta(seconds=30))
    queue.fail(third, "archivo dañado")

    assert job_row(db, done) == ("completed", 1, None, False, True, True)
    assert job_row(db, retried) == ("pending", 1, "R2 no responde", True, True, False)
    assert job_row(db, failed) == ("failed", 1, "archivo dañado", False, True, True)


@pytest.mark.parametrize("retryable", [True, False])
def test_fail_records_whether_processing_again_could_work(
    db: Connection, organization: int, retryable: bool
) -> None:
    queue = PostgresJobQueue(db)
    job_id = add_job(db, organization)
    job = queue.claim(["ingest"])
    assert job is not None

    queue.fail(job, "R2 no responde", retryable=retryable)

    row = db.execute(
        "SELECT retryable FROM pipeline_jobs WHERE id = %s", (job_id,)
    ).fetchone()
    assert row == (retryable,)


def test_satisfies_the_protocol(db: Connection) -> None:
    queue: JobQueue = PostgresJobQueue(db)

    assert queue.claim([]) is None


def test_two_workers_never_take_the_same_job(
    committed: tuple[Connection, Connection, int],
) -> None:
    worker_a, worker_b, organization_id = committed
    jobs = {add_job(worker_a, organization_id) for _ in range(2)}

    # El worker A tiene su trabajo tomado y sin confirmar mientras B busca.
    with worker_a.transaction():
        taken_by_a = PostgresJobQueue(worker_a).claim(["ingest"])
        taken_by_b = PostgresJobQueue(worker_b).claim(["ingest"])
        nothing_left = PostgresJobQueue(worker_b).claim(["ingest"])

    assert taken_by_a and taken_by_b
    assert {taken_by_a.id, taken_by_b.id} == jobs
    assert nothing_left is None
