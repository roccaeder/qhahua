"""Contratos de los payloads de pipeline_jobs (carpeta contracts/ del repo).

Rails arma el payload y Python lo valida al tomar el trabajo: si no cumple el
contrato, el trabajo falla con el campo exacto en vez de romperse a la mitad.
"""

import json
from dataclasses import dataclass
from functools import cache
from pathlib import Path
from typing import Any

from jsonschema import Draft202012Validator, ValidationError

# pipeline/src/qhahua_etl/shared/contracts.py → raíz del repo.
CONTRACTS_DIR = Path(__file__).resolve().parents[4] / "contracts"
WHOLE_PAYLOAD = "(payload)"


@dataclass(frozen=True, slots=True)
class ContractError:
    field: str
    message: str


def validate(kind: str, payload: Any) -> list[ContractError]:
    """Errores del payload frente al contrato de su tipo; vacía si cumple."""
    errors = _validator(kind).iter_errors(payload)
    # jsonschema puede informar el mismo campo más de una vez (un error de
    # "required" por cada campo que falta): se deja uno solo.
    unique = {found for error in errors for found in _describe(error)}
    return sorted(unique, key=lambda error: (error.field, error.message))


@cache
def _validator(kind: str) -> Draft202012Validator:
    schema_path = CONTRACTS_DIR / f"{kind}.schema.json"
    schema = json.loads(schema_path.read_text(encoding="utf-8"))
    Draft202012Validator.check_schema(schema)
    return Draft202012Validator(schema)


def _describe(error: ValidationError) -> list[ContractError]:
    """Traduce un error de jsonschema al campo que lo causa."""
    instance = error.instance if isinstance(error.instance, dict) else {}
    schema = error.schema if isinstance(error.schema, dict) else {}
    if error.validator == "required":
        return [
            ContractError(name, "falta")
            for name in schema.get("required", [])
            if name not in instance
        ]
    if error.validator == "additionalProperties":
        known = schema.get("properties", {})
        return [
            ContractError(name, "campo desconocido")
            for name in instance
            if name not in known
        ]
    field = ".".join(str(part) for part in error.absolute_path) or WHOLE_PAYLOAD
    return [ContractError(field, error.message)]
