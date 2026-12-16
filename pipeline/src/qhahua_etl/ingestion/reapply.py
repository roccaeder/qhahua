"""Handler del kind "reapply": vuelve a clasificar las filas de una empresa.

Lo pide Rails cuando alguien decide en la revisión. Usa el catálogo actual,
con la memoria de decisiones primero, y no relee los Excel. Repetirlo da el
mismo resultado, así que un reintento no hace daño.
"""

from qhahua_etl.catalog.repository import CatalogRepository
from qhahua_etl.ingestion.enrichment import reclassify
from qhahua_etl.ingestion.items import ClassifiedItemRepository
from qhahua_etl.shared.job_queue import Job


class ReapplyHandler:
    def __init__(
        self, catalogs: CatalogRepository, items: ClassifiedItemRepository
    ) -> None:
        self._catalogs = catalogs
        self._items = items

    def run(self, job: Job) -> None:
        organization_id = job.organization_id
        rows = self._items.load(organization_id)
        if rows.is_empty():
            return
        catalog = self._catalogs.load(organization_id)
        self._items.update(organization_id, reclassify(rows, catalog))

    def give_up(self, job: Job, error: str) -> None:
        # No hay nada propio que cerrar: las filas quedan con su clasificación
        # anterior y el motivo queda en pipeline_jobs.last_error.
        pass
