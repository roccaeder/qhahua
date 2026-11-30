import logging
import os
import signal
from types import FrameType

import psycopg

log = logging.getLogger("qhahua_etl.worker")

# Cada cuántos segundos el worker revisa si le pidieron detenerse.
POLL_SECONDS = 1.0

_stopping = False


def _request_stop(signum: int, _frame: FrameType | None) -> None:
    global _stopping
    if not _stopping:
        log.info("Señal %s recibida, deteniendo…", signal.Signals(signum).name)
    _stopping = True


def main() -> None:
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s"
    )
    # Ctrl+C (SIGINT) en desarrollo; SIGTERM lo envían foreman, Docker y Kamal.
    signal.signal(signal.SIGINT, _request_stop)
    signal.signal(signal.SIGTERM, _request_stop)

    with psycopg.connect(os.environ["ETL_DATABASE_URL"], autocommit=True) as conn:
        conn.execute("LISTEN pipeline_jobs")
        log.info("Escuchando pipeline_jobs…")
        while not _stopping:
            # Espera mensajes hasta POLL_SECONDS y vuelve a revisar _stopping,
            # así un trabajo en curso termina antes de salir.
            for notify in conn.notifies(timeout=POLL_SECONDS):
                log.info("NOTIFY recibido: %s", notify.payload)

    log.info("Worker detenido")


if __name__ == "__main__":
    main()
