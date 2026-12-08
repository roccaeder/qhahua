"""Handler del kind "ingest": lee el Excel de un lote, completa cada fila
(atributos, clasificación, costo puesto, precio atípico) y la carga.

Si se cae entre la carga y el cierre del lote, el reintento vuelve a cargar:
la carga reemplaza las filas del lote, así que no duplica.
"""

from qhahua_etl.catalog.repository import CatalogRepository
from qhahua_etl.ingestion.batches import BatchRepository, Step
from qhahua_etl.ingestion.enrichment import enrich
from qhahua_etl.ingestion.items import ItemRepository
from qhahua_etl.ingestion.veritrade import (
    ReadResult,
    read_veritrade_header,
    read_veritrade_rows,
)
from qhahua_etl.shared.errors import PermanentError
from qhahua_etl.shared.file_store import FileStore
from qhahua_etl.shared.job_queue import Job


class BatchNotQueued(PermanentError):
    pass


class IngestHandler:
    def __init__(
        self,
        batches: BatchRepository,
        files: FileStore,
        catalogs: CatalogRepository,
        items: ItemRepository,
    ) -> None:
        self._batches = batches
        self._files = files
        self._catalogs = catalogs
        self._items = items

    def run(self, job: Job) -> None:
        organization_id = job.organization_id
        batch_id = int(job.payload["import_batch_id"])
        if not self._batches.start(organization_id, batch_id):
            raise BatchNotQueued(f"El lote {batch_id} no está en cola")

        # Cada paso queda en el lote para que la pantalla muestre el avance.
        with self._files.local_path(job.payload["file_key"]) as path:
            header = read_veritrade_header(path)
            self._batches.advance(organization_id, batch_id, Step.CLEAN)
            result = ReadResult(header, read_veritrade_rows(path, header))
        self._batches.advance(organization_id, batch_id, Step.CLASSIFY)
        rows = enrich(result.rows, self._catalogs.load(organization_id))
        self._batches.advance(organization_id, batch_id, Step.LOAD)
        self._items.replace(organization_id, batch_id, rows)
        self._batches.complete(organization_id, batch_id, result.summary())

    def give_up(self, job: Job, error: str) -> None:
        # El motivo queda en pipeline_jobs.last_error; el lote solo cambia de estado.
        self._batches.fail(job.organization_id, int(job.payload["import_batch_id"]))
