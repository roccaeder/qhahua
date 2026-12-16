from collections.abc import Iterator, Mapping
from contextlib import contextmanager
from pathlib import Path

import polars as pl
import pytest

from qhahua_etl.exports.handler import ExportHandler, RequestNotQueued
from qhahua_etl.exports.repository import ROW_SCHEMA, ExportRequest
from qhahua_etl.shared.errors import PermanentError
from qhahua_etl.shared.job_queue import Job

ORGANIZATION = 7
REQUEST = 11
FILTER = {"country": "CHINA"}


class FakeRequests:
    def __init__(self, queued: bool = True) -> None:
        self.queued = queued
        self.completed: list[tuple[int, int, int]] = []
        self.failed: list[tuple[int, int]] = []

    def start(self, organization_id: int, request_id: int) -> ExportRequest | None:
        return ExportRequest(FILTER, "abcdkey") if self.queued else None

    def complete(self, organization_id: int, request_id: int, row_count: int) -> None:
        self.completed.append((organization_id, request_id, row_count))

    def fail(self, organization_id: int, request_id: int) -> None:
        self.failed.append((organization_id, request_id))


class FakeRows:
    def __init__(self, count: int) -> None:
        self.count = count
        self.asked: list[tuple[int, Mapping[str, str]]] = []

    def rows(
        self, organization_id: int, filter_params: Mapping[str, str]
    ) -> pl.DataFrame:
        self.asked.append((organization_id, filter_params))
        row = (None, "TERMO", *[None] * 4, False, *[None] * 7)
        return pl.DataFrame([row] * self.count, schema=ROW_SCHEMA, orient="row")


class FakeFiles:
    def __init__(self) -> None:
        self.stored: dict[str, bytes] = {}

    @contextmanager
    def local_path(self, key: str) -> Iterator[Path]:
        raise NotImplementedError

    def store(self, key: str, source: Path) -> None:
        self.stored[key] = source.read_bytes()


def make_job() -> Job:
    payload = {
        "schema_version": 1,
        "organization_id": ORGANIZATION,
        "export_request_id": REQUEST,
    }
    return Job(
        id=1, organization_id=ORGANIZATION, kind="export", payload=payload, attempts=1
    )


def test_builds_the_excel_with_the_request_filter_and_counts_its_rows() -> None:
    requests, rows, files = FakeRequests(), FakeRows(3), FakeFiles()

    ExportHandler(requests, rows, files).run(make_job())

    assert rows.asked == [(ORGANIZATION, FILTER)]
    assert files.stored["abcdkey"].startswith(b"PK")  # un .xlsx es un zip
    assert requests.completed == [(ORGANIZATION, REQUEST, 3)]


def test_a_request_no_longer_queued_fails_without_retrying() -> None:
    requests, files = FakeRequests(queued=False), FakeFiles()

    with pytest.raises(RequestNotQueued):
        ExportHandler(requests, FakeRows(1), files).run(make_job())

    assert issubclass(RequestNotQueued, PermanentError)
    assert (files.stored, requests.completed) == ({}, [])


def test_giving_up_leaves_the_request_failed() -> None:
    requests = FakeRequests()

    ExportHandler(requests, FakeRows(0), FakeFiles()).give_up(make_job(), "boom")

    assert requests.failed == [(ORGANIZATION, REQUEST)]
