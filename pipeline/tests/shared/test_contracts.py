import json
from pathlib import Path

import pytest

from qhahua_etl.shared.contracts import CONTRACTS_DIR, ContractError, validate

FIXTURES = CONTRACTS_DIR / "fixtures" / "ingest"
VALID = sorted((FIXTURES / "valid").glob("*.json"))
INVALID = sorted((FIXTURES / "invalid").glob("*.json"))


def load(path: Path) -> object:
    return json.loads(path.read_text(encoding="utf-8"))


def expected_field(path: Path) -> str:
    """Los fixtures inválidos se llaman <campo>--<motivo>.json."""
    return path.stem.split("--")[0]


def test_there_are_fixtures_on_both_sides() -> None:
    assert VALID
    assert INVALID


@pytest.mark.parametrize("path", VALID, ids=lambda path: path.stem)
def test_valid_fixtures_pass(path: Path) -> None:
    assert validate("ingest", load(path)) == []


@pytest.mark.parametrize("path", INVALID, ids=lambda path: path.stem)
def test_invalid_fixtures_name_the_failing_field(path: Path) -> None:
    errors = validate("ingest", load(path))

    assert [error.field for error in errors] == [expected_field(path)]


def test_reports_every_missing_field() -> None:
    assert validate("ingest", {"schema_version": 1}) == [
        ContractError("file_key", "falta"),
        ContractError("import_batch_id", "falta"),
        ContractError("organization_id", "falta"),
    ]


def test_a_payload_that_is_not_an_object_fails_as_a_whole() -> None:
    (error,) = validate("ingest", ["no", "es", "un", "objeto"])

    assert error.field == "(payload)"


def test_an_unknown_kind_has_no_contract() -> None:
    with pytest.raises(FileNotFoundError):
        validate("unknown_kind", {})
