from collections.abc import Iterator
from contextlib import contextmanager
from datetime import date
from pathlib import Path

import polars as pl
import pytest
import xlsxwriter

from qhahua_etl.catalog.models import Catalog, Rule
from qhahua_etl.catalog.repository import CatalogRepository
from qhahua_etl.ingestion.batches import BatchRepository, Step
from qhahua_etl.ingestion.handler import BatchNotQueued, IngestHandler
from qhahua_etl.ingestion.items import ItemRepository
from qhahua_etl.ingestion.veritrade import NotAVeritradeFile, ReadSummary
from qhahua_etl.shared.file_store import FileStore
from qhahua_etl.shared.job_queue import Job
from tests.ingestion.veritrade_file import VALID_ROW, write_veritrade

TERMO_FAMILY = 30


class FakeBatches:
    def __init__(self, startable: bool = True) -> None:
        self.startable = startable
        self.started: list[tuple[int, int]] = []
        self.steps: list[Step] = []
        self.completed: list[tuple[int, int, ReadSummary]] = []
        self.failed: list[tuple[int, int]] = []

    def start(self, organization_id: int, batch_id: int) -> bool:
        self.started.append((organization_id, batch_id))
        return self.startable

    def advance(self, organization_id: int, batch_id: int, step: Step) -> None:
        self.steps.append(step)

    def complete(
        self, organization_id: int, batch_id: int, summary: ReadSummary
    ) -> None:
        self.completed.append((organization_id, batch_id, summary))

    def fail(self, organization_id: int, batch_id: int) -> None:
        self.failed.append((organization_id, batch_id))


class FakeFiles:
    def __init__(self, files: dict[str, Path]) -> None:
        self.files = files

    @contextmanager
    def local_path(self, key: str) -> Iterator[Path]:
        yield self.files[key]

    def store(self, key: str, source: Path) -> None:
        self.files[key] = source


class FakeCatalogs:
    def __init__(self) -> None:
        self.loaded: list[int] = []

    def load(self, organization_id: int) -> Catalog:
        self.loaded.append(organization_id)
        return Catalog(rules=(Rule("termo", TERMO_FAMILY),), materials=(), brands=())


class FakeItems:
    def __init__(self) -> None:
        self.replaced: list[tuple[int, int, pl.DataFrame]] = []

    def replace(self, organization_id: int, batch_id: int, rows: pl.DataFrame) -> None:
        self.replaced.append((organization_id, batch_id, rows))


def make_job(batch_id: int = 20) -> Job:
    payload = {
        "schema_version": 1,
        "organization_id": 7,
        "import_batch_id": batch_id,
        "file_key": "clave-del-excel",
    }
    return Job(id=1, organization_id=7, kind="ingest", payload=payload, attempts=1)


def make_handler(
    batches: FakeBatches,
    files: dict[str, Path] | None = None,
    items: FakeItems | None = None,
) -> IngestHandler:
    return IngestHandler(
        batches=batches,
        files=FakeFiles(files or {}),
        catalogs=FakeCatalogs(),
        items=items or FakeItems(),
    )


def test_loads_the_classified_rows_and_completes_the_batch(tmp_path: Path) -> None:
    path = write_veritrade(tmp_path / "v.xlsx", [VALID_ROW], declared="2")
    batches, items = FakeBatches(), FakeItems()

    make_handler(batches, {"clave-del-excel": path}, items).run(make_job())

    assert batches.started == [(7, 20)]
    assert batches.steps == [Step.CLEAN, Step.CLASSIFY, Step.LOAD]
    ((organization_id, batch_id, rows),) = items.replaced
    assert (organization_id, batch_id) == (7, 20)
    assert rows["product_family_id"].to_list() == [TERMO_FAMILY]
    ((_, _, summary),) = batches.completed
    assert summary == ReadSummary(
        period_from=date(2023, 1, 1),
        period_to=date(2026, 11, 30),
        declared_rows=2,
        rows_read=1,
        rows_with_errors=0,
    )


def test_a_batch_that_is_not_queued_is_a_permanent_error() -> None:
    batches, items = FakeBatches(startable=False), FakeItems()

    with pytest.raises(BatchNotQueued):
        make_handler(batches, items=items).run(make_job())

    assert items.replaced == []
    assert batches.completed == []


def test_a_file_that_is_not_from_veritrade_loads_nothing(tmp_path: Path) -> None:
    path = tmp_path / "presupuesto.xlsx"
    workbook = xlsxwriter.Workbook(path)
    workbook.add_worksheet().write_row(0, 0, ["Mes", "Monto"])
    workbook.close()
    batches, items = FakeBatches(), FakeItems()

    with pytest.raises(NotAVeritradeFile):
        make_handler(batches, {"clave-del-excel": path}, items).run(make_job())

    # Falla en el control: el lote queda en ese paso.
    assert batches.steps == []
    assert items.replaced == []
    assert batches.completed == []


def test_give_up_fails_the_batch() -> None:
    batches = FakeBatches()

    make_handler(batches).give_up(make_job(), "se cayó")

    assert batches.failed == [(7, 20)]


def test_fakes_follow_the_protocols() -> None:
    batches: BatchRepository = FakeBatches()
    files: FileStore = FakeFiles({})
    catalogs: CatalogRepository = FakeCatalogs()
    items: ItemRepository = FakeItems()
    assert batches and files and catalogs and items
