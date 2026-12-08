from pathlib import Path

from qhahua_etl.shared.job_queue import Job
from qhahua_etl.worker import StopSignal, build_handlers, run
from tests.conftest import Connection, add_batch, add_job
from tests.ingestion.veritrade_file import VALID_ROW, write_veritrade
from tests.test_worker import FakeHandler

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

    def stop_worker(job: Job) -> None:
        stop.requested = True  # Detiene el worker después de este trabajo.

    handler = FakeHandler(stop_worker)
    run(worker, {"ingest": handler}, stop)

    assert handler.handled == [job_id]
    row = observer.execute(
        "SELECT status FROM pipeline_jobs WHERE id = %s", (job_id,)
    ).fetchone()
    assert row == ("completed",)


def test_ingests_an_uploaded_file_end_to_end(
    committed: tuple[Connection, Connection, int], tmp_path: Path
) -> None:
    worker, observer, organization_id = committed
    batch_id = add_batch(worker, organization_id, status="queued")
    key = "abcd1234veritrade"
    stored = tmp_path / key[0:2] / key[2:4] / key
    stored.parent.mkdir(parents=True)
    write_veritrade(stored, [VALID_ROW, VALID_ROW], declared="3")
    add_job(
        worker,
        organization_id,
        payload=VALID_PAYLOAD
        | {
            "organization_id": organization_id,
            "import_batch_id": batch_id,
            "file_key": key,
        },
    )
    stop = StopSignal()
    handlers = build_handlers(worker, tmp_path)
    ingest = handlers["ingest"]

    class StopAfterIngest:
        def run(self, job: Job) -> None:
            ingest.run(job)
            stop.requested = True

        def give_up(self, job: Job, error: str) -> None:
            ingest.give_up(job, error)
            stop.requested = True

    run(worker, {"ingest": StopAfterIngest()}, stop)

    row = observer.execute(
        "SELECT status, declared_rows, rows_read, rows_with_errors"
        " FROM import_batches WHERE id = %s",
        (batch_id,),
    ).fetchone()
    assert row == ("completed", 3, 2, 0)
    loaded = observer.execute(
        "SELECT excel_row, review_reason FROM normalized_import_items"
        " WHERE import_batch_id = %s ORDER BY excel_row",
        (batch_id,),
    ).fetchall()
    # Sin reglas en el catálogo: las filas se cargan con su motivo de revisión.
    assert loaded == [(7, "unclassified"), (8, "unclassified")]
