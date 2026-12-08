from qhahua_etl.shared.job_queue import Job
from qhahua_etl.worker import StopSignal, run
from tests.conftest import Connection, add_job

VALID_PAYLOAD = {
    "schema_version": 1,
    "organization_id": 1,
    "import_batch_id": 2,
    "file_key": "abc",
}


def test_on_start_processes_what_was_left_pending(
    committed: tuple[Connection, Connection, int],
) -> None:
    worker, observer, organization_id = committed
    job_id = add_job(worker, organization_id, payload=VALID_PAYLOAD)
    stop = StopSignal()
    handled: list[int] = []

    def handler(job: Job) -> None:
        handled.append(job.id)
        stop.requested = True  # Detiene el worker después de este trabajo.

    run(worker, {"ingest": handler}, stop)

    assert handled == [job_id]
    row = observer.execute(
        "SELECT status FROM pipeline_jobs WHERE id = %s", (job_id,)
    ).fetchone()
    assert row == ("completed",)
