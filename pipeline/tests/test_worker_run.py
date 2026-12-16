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


FILE_KEY = "abcd1234veritrade"


def store_file(storage_root: Path) -> None:
    """Deja el Excel donde DiskFileStore lo busca, como lo guarda Rails."""
    stored = storage_root / FILE_KEY[0:2] / FILE_KEY[2:4] / FILE_KEY
    stored.parent.mkdir(parents=True)
    write_veritrade(stored, [VALID_ROW, VALID_ROW], declared="3")


def ingest_once(
    worker: Connection, organization_id: int, batch_id: int, storage_root: Path
) -> None:
    """Encola un trabajo ingest del lote y deja que el worker lo procese."""
    add_job(
        worker,
        organization_id,
        payload=VALID_PAYLOAD
        | {
            "organization_id": organization_id,
            "import_batch_id": batch_id,
            "file_key": FILE_KEY,
        },
    )
    stop = StopSignal()
    ingest = build_handlers(worker, storage_root)["ingest"]

    class StopAfterIngest:
        def run(self, job: Job) -> None:
            ingest.run(job)
            stop.requested = True

        def give_up(self, job: Job, error: str) -> None:
            ingest.give_up(job, error)
            stop.requested = True

    run(worker, {"ingest": StopAfterIngest()}, stop)


def test_ingests_an_uploaded_file_end_to_end(
    committed: tuple[Connection, Connection, int], tmp_path: Path
) -> None:
    worker, observer, organization_id = committed
    batch_id = add_batch(worker, organization_id, status="queued")
    store_file(tmp_path)

    ingest_once(worker, organization_id, batch_id, tmp_path)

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


def test_processing_a_batch_again_leaves_the_same_rows(
    committed: tuple[Connection, Connection, int], tmp_path: Path
) -> None:
    worker, observer, organization_id = committed
    batch_id = add_batch(worker, organization_id, status="queued")
    store_file(tmp_path)
    ingest_once(worker, organization_id, batch_id, tmp_path)

    # "Procesar de nuevo" en Rails: el lote vuelve a la cola con sus filas
    # de la pasada anterior todavía guardadas.
    worker.execute(
        "UPDATE import_batches SET status = 'queued' WHERE id = %s", (batch_id,)
    )
    ingest_once(worker, organization_id, batch_id, tmp_path)

    row = observer.execute(
        "SELECT b.status, count(i.id) FROM import_batches b"
        " LEFT JOIN normalized_import_items i ON i.import_batch_id = b.id"
        " WHERE b.id = %s GROUP BY b.status",
        (batch_id,),
    ).fetchone()
    assert row == ("completed", 2)


def test_the_worker_handles_ingest_reapply_and_export(
    db: Connection, tmp_path: Path
) -> None:
    assert build_handlers(db, tmp_path).keys() == {"ingest", "reapply", "export"}
