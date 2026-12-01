import logging
import os
import signal
from types import FrameType

import psycopg

log = logging.getLogger("qhahua_etl.worker")

CHANNEL = "pipeline_jobs"

# Cada cuántos segundos el worker revisa si le pidieron detenerse.
POLL_SECONDS = 1.0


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


def handle_notification(payload: str) -> None:
    """Procesa un mensaje recibido por el canal.

    No sabe nada de la conexión a Postgres, así se puede probar sola.
    """
    log.info("NOTIFY recibido: %s", payload)


def main() -> None:
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s"
    )
    stop = StopSignal()
    stop.install()

    with psycopg.connect(os.environ["ETL_DATABASE_URL"], autocommit=True) as conn:
        conn.execute(f"LISTEN {CHANNEL}")
        log.info("Escuchando %s…", CHANNEL)
        while not stop.requested:
            # Espera mensajes hasta POLL_SECONDS y vuelve a revisar la señal,
            # así un trabajo en curso termina antes de salir.
            for notify in conn.notifies(timeout=POLL_SECONDS):
                handle_notification(notify.payload)

    log.info("Worker detenido")


if __name__ == "__main__":
    main()
