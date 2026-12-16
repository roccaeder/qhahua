"""Worker: toma trabajos de pipeline_jobs y los despacha según su kind."""

import logging
import os
import signal
from collections.abc import Callable, Mapping
from datetime import timedelta
from pathlib import Path
from types import FrameType
from typing import Protocol

import psycopg

from qhahua_etl.catalog.repository import PostgresCatalogRepository
from qhahua_etl.exports.handler import ExportHandler
from qhahua_etl.exports.repository import (
    PostgresExportRequestRepository,
    PostgresExportRowRepository,
)
from qhahua_etl.ingestion.batches import PostgresBatchRepository
from qhahua_etl.ingestion.handler import IngestHandler
from qhahua_etl.ingestion.items import PostgresItemRepository
from qhahua_etl.ingestion.reapply import ReapplyHandler
from qhahua_etl.shared.contracts import ContractError, validate
from qhahua_etl.shared.database import connect
from qhahua_etl.shared.errors import PermanentError
from qhahua_etl.shared.file_store import DiskFileStore
from qhahua_etl.shared.job_queue import Job, JobQueue, PostgresJobQueue

log = logging.getLogger("qhahua_etl.worker")

CHANNEL = "pipeline_jobs"

# Cada cuántos segundos el worker deja de esperar avisos para revisar la cola
# (reintentos programados, avisos perdidos) y si le pidieron detenerse.
POLL_SECONDS = 1.0

MAX_ATTEMPTS = 3
# Espera antes del 2.º intento; se duplica en cada reintento (30 s, 60 s…).
RETRY_BASE_DELAY = timedelta(seconds=30)

type Validator = Callable[[str, object], list[ContractError]]


class Handler(Protocol):
    def run(self, job: Job) -> None:
        """Hace el trabajo. PermanentError = falla sin reintentar."""
        ...

    def give_up(self, job: Job, error: str) -> None:
        """El worker se rindió con este trabajo: deja lo suyo en estado final."""
        ...


type Connection = psycopg.Connection[psycopg.rows.TupleRow]


def build_handlers(connection: Connection, storage_root: Path) -> dict[str, Handler]:
    """Un kind nuevo = un handler nuevo aquí, sin tocar los demás."""
    catalogs = PostgresCatalogRepository(connection)
    items = PostgresItemRepository(connection)
    files = DiskFileStore(storage_root)
    return {
        "ingest": IngestHandler(
            batches=PostgresBatchRepository(connection),
            files=files,
            catalogs=catalogs,
            items=items,
        ),
        "reapply": ReapplyHandler(catalogs=catalogs, items=items),
        "export": ExportHandler(
            requests=PostgresExportRequestRepository(connection),
            rows=PostgresExportRowRepository(connection),
            files=files,
        ),
    }


class StopSignal:
    """Recuerda si el proceso recibió una señal para detenerse.

    En vez de cortar en seco, el worker termina lo que está haciendo y sale.
    """

    def __init__(self) -> None:
        self.requested = False

    def request(self, signum: int, _frame: FrameType | None) -> None:
        if not self.requested:
            log.info("Señal %s recibida, deteniendo…", signal.Signals(signum).name)
        self.requested = True

    def install(self) -> None:
        # Ctrl+C (SIGINT) en desarrollo; SIGTERM lo envían foreman, Docker y Kamal.
        signal.signal(signal.SIGINT, self.request)
        signal.signal(signal.SIGTERM, self.request)


def retry_delay(attempts: int) -> timedelta:
    """Espera después del intento número `attempts` (1, 2…)."""
    factor: int = 2 ** (attempts - 1)
    return RETRY_BASE_DELAY * factor


def process_next(
    queue: JobQueue,
    handlers: Mapping[str, Handler],
    validator: Validator = validate,
) -> bool:
    """Procesa un trabajo. Devuelve False si no había ninguno."""
    job = queue.claim(handlers.keys())
    if job is None:
        return False

    errors = validator(job.kind, job.payload)
    if errors:
        # Reintentar no arregla un payload mal armado: falla de inmediato. No
        # se avisa al handler: sin un payload válido no sabría qué cerrar.
        queue.fail(job, _contract_message(errors))
        return True

    handler = handlers[job.kind]
    try:
        handler.run(job)
    except PermanentError as error:
        log.warning("Trabajo %s (%s) falló: %s", job.id, job.kind, error)
        _give_up(queue, handler, job, str(error))
    except Exception as error:  # Cualquier otro error se reintenta.
        log.exception("Trabajo %s (%s) falló", job.id, job.kind)
        message = f"{type(error).__name__}: {error}"
        if job.attempts < MAX_ATTEMPTS:
            queue.retry_later(job, message, retry_delay(job.attempts))
        else:
            # Se agotaron los intentos, pero la causa fue pasajera: la persona
            # puede procesarlo de nuevo más tarde.
            _give_up(queue, handler, job, message, retryable=True)
    else:
        queue.complete(job)
    return True


def drain(queue: JobQueue, handlers: Mapping[str, Handler], stop: StopSignal) -> None:
    """Procesa todo lo pendiente, salvo que pidan detenerse."""
    while not stop.requested and process_next(queue, handlers):
        pass


def run(
    connection: Connection,
    handlers: Mapping[str, Handler],
    stop: StopSignal,
) -> None:
    queue = PostgresJobQueue(connection)
    connection.execute(f"LISTEN {CHANNEL}")
    log.info("Escuchando %s…", CHANNEL)
    # Al arrancar: lo que quedó pendiente mientras el worker estaba apagado.
    drain(queue, handlers, stop)
    while not stop.requested:
        for _ in connection.notifies(timeout=POLL_SECONDS, stop_after=1):
            pass
        drain(queue, handlers, stop)


def main() -> None:
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s"
    )
    stop = StopSignal()
    stop.install()

    storage_root = Path(os.environ["ETL_STORAGE_ROOT"])
    with connect(os.environ["ETL_DATABASE_URL"]) as conn:
        run(conn, build_handlers(conn, storage_root), stop)

    log.info("Worker detenido")


def _give_up(
    queue: JobQueue,
    handler: Handler,
    job: Job,
    message: str,
    *,
    retryable: bool = False,
) -> None:
    queue.fail(job, message, retryable=retryable)
    try:
        handler.give_up(job, message)
    except Exception:
        # El trabajo ya quedó failed; un error aquí no debe detener el worker.
        log.exception("Trabajo %s (%s): give_up falló", job.id, job.kind)


def _contract_message(errors: list[ContractError]) -> str:
    details = "; ".join(f"{error.field}: {error.message}" for error in errors)
    return f"El payload no cumple el contrato: {details}"


if __name__ == "__main__":
    main()
