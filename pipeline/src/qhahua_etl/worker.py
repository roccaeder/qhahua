import logging
import os

import psycopg

log = logging.getLogger("qhahua_etl.worker")


def main() -> None:
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s"
    )
    with psycopg.connect(os.environ["ETL_DATABASE_URL"], autocommit=True) as conn:
        conn.execute("LISTEN pipeline_jobs")
        log.info("Escuchando pipeline_jobs…")
        for notify in conn.notifies():
            log.info("NOTIFY recibido: %s", notify.payload)


if __name__ == "__main__":
    main()
