from collections.abc import Iterator
from contextlib import contextmanager
from datetime import date
from pathlib import Path

import pytest
import xlsxwriter

from qhahua_etl.ingestion.batches import BatchRepository
from qhahua_etl.ingestion.handler import BatchNotQueued, IngestHandler
from qhahua_etl.ingestion.veritrade import NotAVeritradeFile, ReadSummary
from qhahua_etl.shared.file_store import FileStore
from qhahua_etl.shared.job_queue import Job
from tests.ingestion.veritrade_file import VALID_ROW, write_veritrade


class FakeBatches:
    def __init__(self, startable: bool = True) -> None:
        self.startable = startable
        self.started: list[tuple[int, int]] = []
        self.completed: list[tuple[int, int, ReadSummary]] = []
        self.failed: list[tuple[int, int]] = []

    def start(self, organization_id: int, batch_id: int) -> bool:
        self.started.append((organization_id, batch_id))
        return self.startable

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


def make_job(batch_id: int = 20) -> Job:
    payload = {
        "schema_version": 1,
        "organization_id": 7,
        "import_batch_id": batch_id,
        "file_key": "clave-del-excel",
    }
    return Job(id=1, organization_id=7, kind="ingest", payload=payload, attempts=1)


def test_reads_the_file_and_completes_the_batch_with_its_summary(
    tmp_path: Path,
) -> None:
    path = write_veritrade(tmp_path / "v.xlsx", [VALID_ROW], declared="2")
    batches = FakeBatches()

    IngestHandler(batches, FakeFiles({"clave-del-excel": path})).run(make_job())

    assert batches.started == [(7, 20)]
    ((organization_id, batch_id, summary),) = batches.completed
    assert (organization_id, batch_id) == (7, 20)
    assert summary == ReadSummary(
        period_from=date(2023, 1, 1),
        period_to=date(2026, 11, 30),
        declared_rows=2,
        rows_read=1,
        rows_with_errors=0,
    )


def test_a_batch_that_is_not_queued_is_a_permanent_error(tmp_path: Path) -> None:
    batches = FakeBatches(startable=False)

    with pytest.raises(BatchNotQueued):
        IngestHandler(batches, FakeFiles({})).run(make_job())

    assert batches.completed == []


def test_a_file_that_is_not_from_veritrade_leaves_the_batch_unfinished(
    tmp_path: Path,
) -> None:
    path = tmp_path / "presupuesto.xlsx"
    workbook = xlsxwriter.Workbook(path)
    workbook.add_worksheet().write_row(0, 0, ["Mes", "Monto"])
    workbook.close()
    batches = FakeBatches()

    with pytest.raises(NotAVeritradeFile):
        IngestHandler(batches, FakeFiles({"clave-del-excel": path})).run(make_job())

    assert batches.completed == []


def test_give_up_fails_the_batch() -> None:
    batches = FakeBatches()

    IngestHandler(batches, FakeFiles({})).give_up(make_job(), "se cayó")

    assert batches.failed == [(7, 20)]


def test_fakes_follow_the_protocols() -> None:
    batches: BatchRepository = FakeBatches()
    files: FileStore = FakeFiles({})
    assert batches and files
