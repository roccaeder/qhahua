from decimal import Decimal

import polars as pl

from qhahua_etl.catalog.models import Catalog, Decision
from qhahua_etl.ingestion.items import LOADED_SCHEMA
from qhahua_etl.ingestion.reapply import ReapplyHandler
from qhahua_etl.shared.job_queue import Job

ORGANIZATION = 7
ALIGNER_FAMILY = 40


class FakeCatalogs:
    def __init__(self) -> None:
        self.loaded: list[int] = []

    def load(self, organization_id: int) -> Catalog:
        self.loaded.append(organization_id)
        decision = Decision("ALINEADOR DENTAL", ALIGNER_FAMILY)
        return Catalog(rules=(), materials=(), brands=(), decisions=(decision,))


class FakeItems:
    def __init__(self, *descriptions: str) -> None:
        self.rows = pl.DataFrame(
            [
                (index, 1, text, Decimal(10), Decimal(1), "U")
                for index, text in enumerate(descriptions, start=1)
            ],
            schema=LOADED_SCHEMA,
            orient="row",
        )
        self.updated: list[tuple[int, pl.DataFrame]] = []

    def load(self, organization_id: int) -> pl.DataFrame:
        return self.rows

    def update(self, organization_id: int, rows: pl.DataFrame) -> None:
        self.updated.append((organization_id, rows))


def make_job() -> Job:
    payload = {"schema_version": 1, "organization_id": ORGANIZATION}
    return Job(
        id=1, organization_id=ORGANIZATION, kind="reapply", payload=payload, attempts=1
    )


def test_reclassifies_the_rows_with_the_current_catalog() -> None:
    catalogs = FakeCatalogs()
    items = FakeItems("ALINEADOR DENTAL", "SILLA DE OFICINA")

    ReapplyHandler(catalogs, items).run(make_job())

    assert catalogs.loaded == [ORGANIZATION]
    [(organization_id, rows)] = items.updated
    assert organization_id == ORGANIZATION
    assert rows.select("id", "product_family_id", "classification_method").rows() == [
        (1, ALIGNER_FAMILY, "manual"),
        (2, None, "group"),
    ]


def test_an_organization_without_rows_has_nothing_to_update() -> None:
    catalogs = FakeCatalogs()
    items = FakeItems()

    ReapplyHandler(catalogs, items).run(make_job())

    assert (catalogs.loaded, items.updated) == ([], [])
