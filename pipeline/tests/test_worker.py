import logging
import signal

import pytest

from qhahua_etl.worker import StopSignal, handle_notification


def test_handle_notification_logs_the_payload(caplog: pytest.LogCaptureFixture) -> None:
    with caplog.at_level(logging.INFO, logger="qhahua_etl.worker"):
        handle_notification("hola")

    assert "NOTIFY recibido: hola" in caplog.text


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
