import json
from pathlib import Path

import pytest

from qhahua_etl.shared.contracts import CONTRACTS_DIR, ContractError, validate

# Un tipo de trabajo nuevo se agrega aquí y en test/contracts del lado de Rails.
KINDS = ("ingest", "reapply", "export")
FIXTURES = CONTRACTS_DIR / "fixtures"
VALID = [
    path
    for kind in KINDS
    for path in sorted((FIXTURES / kind / "valid").glob("*.json"))
]
INVALID = [
    path
    for kind in KINDS
    for path in sorted((FIXTURES / kind / "invalid").glob("*.json"))
]


def load(path: Path) -> object:
    return json.loads(path.read_text(encoding="utf-8"))


def kind_of(path: Path) -> str:
    """fixtures/<kind>/(valid|invalid)/<archivo>.json"""
    return path.parent.parent.name


def fixture_id(path: Path) -> str:
    return f"{kind_of(path)}/{path.stem}"


def expected_field(path: Path) -> str:
    """Los fixtures inválidos se llaman <campo>--<motivo>.json."""
    return path.stem.split("--")[0]


@pytest.mark.parametrize("kind", KINDS)
def test_every_kind_has_valid_and_invalid_fixtures(kind: str) -> None:
    assert any(kind_of(path) == kind for path in VALID)
    assert any(kind_of(path) == kind for path in INVALID)


@pytest.mark.parametrize("path", VALID, ids=fixture_id)
def test_valid_fixtures_pass(path: Path) -> None:
    assert validate(kind_of(path), load(path)) == []


@pytest.mark.parametrize("path", INVALID, ids=fixture_id)
def test_invalid_fixtures_name_the_failing_field(path: Path) -> None:
    errors = validate(kind_of(path), load(path))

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
