import logging
import signal
from collections.abc import Callable, Collection
from datetime import timedelta
from typing import Any

import pytest

from qhahua_etl.shared.errors import PermanentError
from qhahua_etl.shared.job_queue import Job
from qhahua_etl.worker import (
    MAX_ATTEMPTS,
    Handler,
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
        self.retryable: list[int] = []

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

    def fail(self, job: Job, error: str, *, retryable: bool = False) -> None:
        self.failed.append((job.id, error))
        if retryable:
            self.retryable.append(job.id)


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


class FakeHandler:
    """Handler que corre una función y recuerda los trabajos que se rindieron."""

    def __init__(self, action: Callable[[Job], object] = lambda job: None) -> None:
        self.action = action
        self.handled: list[int] = []
        self.given_up: list[tuple[int, str]] = []

    def run(self, job: Job) -> None:
        self.handled.append(job.id)
        self.action(job)

    def give_up(self, job: Job, error: str) -> None:
        self.given_up.append((job.id, error))


def boom(job: Job) -> None:
    raise RuntimeError("se cayó R2")


def wrong_file(job: Job) -> None:
    raise PermanentError("No es un Excel de Veritrade")


def test_fake_handler_follows_the_protocol() -> None:
    handler: Handler = FakeHandler()
    assert handler


def test_completes_a_job_whose_handler_succeeds() -> None:
    handler = FakeHandler()
    queue = FakeQueue(make_job())

    assert process_next(queue, {"ingest": handler})

    assert handler.handled == [1]
    assert queue.completed == [1]
    assert handler.given_up == []


def test_returns_false_when_nothing_is_pending() -> None:
    assert process_next(FakeQueue(), {"ingest": FakeHandler()}) is False


def test_dispatches_by_kind() -> None:
    ingest, export = FakeHandler(), FakeHandler()
    queue = FakeQueue(make_job(1, "ingest"), make_job(2, "export"))
    handlers: dict[str, Handler] = {"ingest": ingest, "export": export}

    # "export" no tiene contrato todavía: aquí solo importa el despacho.
    while process_next(queue, handlers, validator=lambda kind, payload: []):
        pass

    assert (ingest.handled, export.handled) == ([1], [2])


def test_leaves_kinds_without_a_handler_waiting() -> None:
    queue = FakeQueue(make_job(1, "ingest"))

    assert process_next(queue, {"export": FakeHandler()}) is False
    assert [job.id for job in queue.pending] == [1]


def test_a_payload_outside_the_contract_fails_without_retries() -> None:
    handler = FakeHandler()
    queue = FakeQueue(make_job(payload={"schema_version": 1}))

    process_next(queue, {"ingest": handler})

    assert handler.handled == []
    assert handler.given_up == []
    assert queue.retried == []
    assert queue.retryable == []
    ((job_id, error),) = queue.failed
    assert job_id == 1
    assert "file_key: falta" in error


@pytest.mark.parametrize(
    ("attempts", "delay"), [(1, timedelta(seconds=30)), (2, timedelta(seconds=60))]
)
def test_a_failing_handler_is_retried_later_with_growing_delay(
    attempts: int, delay: timedelta
) -> None:
    handler = FakeHandler(boom)
    queue = FakeQueue(make_job(attempts=attempts))

    process_next(queue, {"ingest": handler})

    assert queue.retried == [(1, delay)]
    assert queue.failed == []
    assert handler.given_up == []


def test_the_last_attempt_fails_and_the_handler_gives_up() -> None:
    handler = FakeHandler(boom)
    queue = FakeQueue(make_job(attempts=MAX_ATTEMPTS))

    process_next(queue, {"ingest": handler})

    assert queue.retried == []
    assert queue.failed == [(1, "RuntimeError: se cayó R2")]
    assert queue.retryable == [1]
    assert handler.given_up == [(1, "RuntimeError: se cayó R2")]


def test_a_permanent_error_fails_on_the_first_attempt() -> None:
    handler = FakeHandler(wrong_file)
    queue = FakeQueue(make_job(attempts=1))

    process_next(queue, {"ingest": handler})

    assert queue.retried == []
    assert queue.failed == [(1, "No es un Excel de Veritrade")]
    assert queue.retryable == []
    assert handler.given_up == [(1, "No es un Excel de Veritrade")]


def test_an_error_while_giving_up_does_not_stop_the_worker() -> None:
    class BrokenGiveUp(FakeHandler):
        def give_up(self, job: Job, error: str) -> None:
            raise RuntimeError("sin base de datos")

    queue = FakeQueue(make_job(1, attempts=MAX_ATTEMPTS), make_job(2))

    drain(queue, {"ingest": BrokenGiveUp(boom)}, StopSignal())

    # El trabajo 1 quedó failed y el worker siguió con el 2.
    assert [job_id for job_id, _ in queue.failed] == [1]
    assert [job_id for job_id, _ in queue.retried] == [2]


def test_retry_delay_doubles() -> None:
    assert [retry_delay(n) for n in (1, 2, 3)] == [
        timedelta(seconds=30),
        timedelta(seconds=60),
        timedelta(seconds=120),
    ]


def test_drain_processes_everything_left_pending() -> None:
    queue = FakeQueue(make_job(1), make_job(2), make_job(3))

    drain(queue, {"ingest": FakeHandler()}, StopSignal())

    assert queue.completed == [1, 2, 3]


def test_drain_stops_when_asked() -> None:
    stop = StopSignal()
    queue = FakeQueue(make_job(1), make_job(2))

    def stop_after_first(job: Job) -> None:
        stop.requested = True

    drain(queue, {"ingest": FakeHandler(stop_after_first)}, stop)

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
