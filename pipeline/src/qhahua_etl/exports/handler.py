"""Handler del kind "export": arma el Excel de la lista de registros.

Rails crea el pedido (export_requests) con el filtro de la pantalla y la clave
del archivo. Aquí se leen las filas de la empresa con ese filtro, se arma el
Excel y se guarda donde Rails lo sirve. Repetirlo da el mismo archivo.
"""

import tempfile
from pathlib import Path

from qhahua_etl.exports.repository import ExportRequestRepository, ExportRowRepository
from qhahua_etl.exports.workbook import write_workbook
from qhahua_etl.shared.errors import PermanentError
from qhahua_etl.shared.file_store import FileStore
from qhahua_etl.shared.job_queue import Job

FILENAME = "registros.xlsx"


class RequestNotQueued(PermanentError):
    pass


class ExportHandler:
    def __init__(
        self,
        requests: ExportRequestRepository,
        rows: ExportRowRepository,
        files: FileStore,
    ) -> None:
        self._requests = requests
        self._rows = rows
        self._files = files

    def run(self, job: Job) -> None:
        organization_id, request_id = job.organization_id, _request_id(job)
        request = self._requests.start(organization_id, request_id)
        if request is None:
            raise RequestNotQueued(f"El pedido {request_id} ya no está en cola")
        rows = self._rows.rows(organization_id, request.filter)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / FILENAME
            write_workbook(rows, path)
            self._files.store(request.file_key, path)
        self._requests.complete(organization_id, request_id, rows.height)

    def give_up(self, job: Job, error: str) -> None:
        # El motivo técnico queda en pipeline_jobs.last_error; la pantalla
        # muestra un mensaje para personas.
        self._requests.fail(job.organization_id, _request_id(job))


def _request_id(job: Job) -> int:
    return int(job.payload["export_request_id"])
