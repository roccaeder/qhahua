import logging
import signal
from collections.abc import Collection
from datetime import timedelta
from typing import Any

import pytest

from qhahua_etl.shared.job_queue import Job
from qhahua_etl.worker import (
    MAX_ATTEMPTS,
    StopSignal,
    drain,
    process_next,
    retry_delay,
)

VALID_PAYLOAD = {
    "schema_version": 1,
    "organization_id": 1,
    "import_batch_id": 2,
    "file_key": "abc",
}


class FakeQueue:
    """Cola en memoria que cumple el Protocol JobQueue."""

    def __init__(self, *jobs: Job) -> None:
        self.pending = list(jobs)
        self.completed: list[int] = []
        self.retried: list[tuple[int, timedelta]] = []
        self.failed: list[tuple[int, str]] = []

    def claim(self, kinds: Collection[str]) -> Job | None:
        for job in self.pending:
            if job.kind in kinds:
                self.pending.remove(job)
                return job
        return None

    def complete(self, job: Job) -> None:
        self.completed.append(job.id)

    def retry_later(self, job: Job, error: str, delay: timedelta) -> None:
        self.retried.append((job.id, delay))

    def fail(self, job: Job, error: str) -> None:
        self.failed.append((job.id, error))


def make_job(
    job_id: int = 1, kind: str = "ingest", attempts: int = 1, payload: Any = None
) -> Job:
    return Job(
        id=job_id,
        organization_id=1,
        kind=kind,
        payload=VALID_PAYLOAD if payload is None else payload,
        attempts=attempts,
    )


def ok(job: Job) -> None:
    pass


def boom(job: Job) -> None:
    raise RuntimeError("se cayó R2")


def test_completes_a_job_whose_handler_succeeds() -> None:
    handled: list[int] = []
    queue = FakeQueue(make_job())

    assert process_next(queue, {"ingest": lambda job: handled.append(job.id)})

    assert handled == [1]
    assert queue.completed == [1]


def test_returns_false_when_nothing_is_pending() -> None:
    assert process_next(FakeQueue(), {"ingest": ok}) is False


def test_dispatches_by_kind() -> None:
    calls: list[str] = []
    queue = FakeQueue(make_job(1, "ingest"), make_job(2, "export"))
    handlers = {
        "ingest": lambda job: calls.append("ingest"),
        "export": lambda job: calls.append("export"),
    }

    # "export" no tiene contrato todavía: aquí solo importa el despacho.
    while process_next(queue, handlers, validator=lambda kind, payload: []):
        pass

    assert calls == ["ingest", "export"]


def test_leaves_kinds_without_a_handler_waiting() -> None:
    queue = FakeQueue(make_job(1, "ingest"))

    assert process_next(queue, {"export": ok}) is False
    assert [job.id for job in queue.pending] == [1]


def test_a_payload_outside_the_contract_fails_without_retries() -> None:
    handled: list[int] = []
    queue = FakeQueue(make_job(payload={"schema_version": 1}))

    process_next(queue, {"ingest": lambda job: handled.append(job.id)})

    assert handled == []
    assert queue.retried == []
    ((job_id, error),) = queue.failed
    assert job_id == 1
    assert "file_key: falta" in error


@pytest.mark.parametrize(
    ("attempts", "delay"), [(1, timedelta(seconds=30)), (2, timedelta(seconds=60))]
)
def test_a_failing_handler_is_retried_later_with_growing_delay(
    attempts: int, delay: timedelta
) -> None:
    queue = FakeQueue(make_job(attempts=attempts))

    process_next(queue, {"ingest": boom})

    assert queue.retried == [(1, delay)]
    assert queue.failed == []


def test_the_last_attempt_fails_with_the_error() -> None:
    queue = FakeQueue(make_job(attempts=MAX_ATTEMPTS))

    process_next(queue, {"ingest": boom})

    assert queue.retried == []
    assert queue.failed == [(1, "RuntimeError: se cayó R2")]


def test_retry_delay_doubles() -> None:
    assert [retry_delay(n) for n in (1, 2, 3)] == [
        timedelta(seconds=30),
        timedelta(seconds=60),
        timedelta(seconds=120),
    ]


def test_drain_processes_everything_left_pending() -> None:
    queue = FakeQueue(make_job(1), make_job(2), make_job(3))

    drain(queue, {"ingest": ok}, StopSignal())

    assert queue.completed == [1, 2, 3]


def test_drain_stops_when_asked() -> None:
    stop = StopSignal()
    queue = FakeQueue(make_job(1), make_job(2))

    def stop_after_first(job: Job) -> None:
        stop.requested = True

    drain(queue, {"ingest": stop_after_first}, stop)

    assert queue.completed == [1]
    assert [job.id for job in queue.pending] == [2]


def test_stop_signal_starts_not_requested() -> None:
    assert StopSignal().requested is False


@pytest.mark.parametrize("signum", [signal.SIGINT, signal.SIGTERM])
def test_stop_signal_is_requested_by_sigint_and_sigterm(signum: int) -> None:
    stop = StopSignal()

    stop.request(signum, None)

    assert stop.requested is True


def test_stop_signal_logs_only_the_first_signal(
    caplog: pytest.LogCaptureFixture,
) -> None:
    stop = StopSignal()

    with caplog.at_level(logging.INFO, logger="qhahua_etl.worker"):
        stop.request(signal.SIGINT, None)
        stop.request(signal.SIGTERM, None)

    assert caplog.text.count("recibida, deteniendo") == 1
