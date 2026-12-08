"""Worker: toma trabajos de pipeline_jobs y los despacha según su kind."""

import logging
import os
import signal
from collections.abc import Callable, Mapping
from datetime import timedelta
from types import FrameType

import psycopg

from qhahua_etl.shared.contracts import ContractError, validate
from qhahua_etl.shared.job_queue import Job, JobQueue, PostgresJobQueue

log = logging.getLogger("qhahua_etl.worker")

CHANNEL = "pipeline_jobs"

# Cada cuántos segundos el worker deja de esperar avisos para revisar la cola
# (reintentos programados, avisos perdidos) y si le pidieron detenerse.
POLL_SECONDS = 1.0

MAX_ATTEMPTS = 3
# Espera antes del 2.º intento; se duplica en cada reintento (30 s, 60 s…).
RETRY_BASE_DELAY = timedelta(seconds=30)

type Handler = Callable[[Job], None]
type Validator = Callable[[str, object], list[ContractError]]

# Un kind nuevo = un handler nuevo aquí. El de "ingest" llega con #58: hasta
# entonces sus trabajos esperan en la cola en vez de fallar.
HANDLERS: Mapping[str, Handler] = {}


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
        # Reintentar no arregla un payload mal armado: falla de inmediato.
        queue.fail(job, _contract_message(errors))
        return True

    try:
        handlers[job.kind](job)
    except Exception as error:  # Cualquier error del handler se reintenta.
        log.exception("Trabajo %s (%s) falló", job.id, job.kind)
        _retry_or_fail(queue, job, f"{type(error).__name__}: {error}")
    else:
        queue.complete(job)
    return True


def drain(queue: JobQueue, handlers: Mapping[str, Handler], stop: StopSignal) -> None:
    """Procesa todo lo pendiente, salvo que pidan detenerse."""
    while not stop.requested and process_next(queue, handlers):
        pass


def run(
    connection: psycopg.Connection[psycopg.rows.TupleRow],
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

    with psycopg.connect(os.environ["ETL_DATABASE_URL"], autocommit=True) as conn:
        run(conn, HANDLERS, stop)

    log.info("Worker detenido")


def _retry_or_fail(queue: JobQueue, job: Job, message: str) -> None:
    if job.attempts < MAX_ATTEMPTS:
        queue.retry_later(job, message, retry_delay(job.attempts))
    else:
        queue.fail(job, message)


def _contract_message(errors: list[ContractError]) -> str:
    details = "; ".join(f"{error.field}: {error.message}" for error in errors)
    return f"El payload no cumple el contrato: {details}"


if __name__ == "__main__":
    main()
