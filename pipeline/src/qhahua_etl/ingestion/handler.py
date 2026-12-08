"""Handler del kind "ingest": lee el Excel de un lote y guarda el resumen.

Por ahora termina el lote después de leerlo; la carga de las filas en
normalized_import_items (#59) entra entre la lectura y el cierre.
"""

from collections.abc import Callable
from pathlib import Path

from qhahua_etl.ingestion.batches import BatchRepository
from qhahua_etl.ingestion.veritrade import ReadResult, read_veritrade
from qhahua_etl.shared.errors import PermanentError
from qhahua_etl.shared.file_store import FileStore
from qhahua_etl.shared.job_queue import Job

type Reader = Callable[[Path], ReadResult]


class BatchNotQueued(PermanentError):
    pass


class IngestHandler:
    def __init__(
        self,
        batches: BatchRepository,
        files: FileStore,
        reader: Reader = read_veritrade,
    ) -> None:
        self._batches = batches
        self._files = files
        self._reader = reader

    def run(self, job: Job) -> None:
        batch_id = int(job.payload["import_batch_id"])
        if not self._batches.start(job.organization_id, batch_id):
            raise BatchNotQueued(f"El lote {batch_id} no está en cola")

        with self._files.local_path(job.payload["file_key"]) as path:
            result = self._reader(path)
        self._batches.complete(job.organization_id, batch_id, result.summary())

    def give_up(self, job: Job, error: str) -> None:
        # El motivo queda en pipeline_jobs.last_error; el lote solo cambia de estado.
        self._batches.fail(job.organization_id, int(job.payload["import_batch_id"]))
