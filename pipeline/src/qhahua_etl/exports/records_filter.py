"""El filtro de la pantalla de registros, traducido a SQL.

Es el mismo Records::Filter de Rails (app/queries/records/filter.rb): Rails lo
valida y lo guarda en export_requests.filter con las mismas claves. Los dos
lados se prueban con los casos de contracts/fixtures/records_filter.json, así
la descarga trae exactamente lo que se ve en la pantalla.
"""

from collections.abc import Mapping
from datetime import date

from psycopg import sql

from qhahua_etl.shared.errors import PermanentError

CHECKED = "1"
# Con subcategoría, o sin ella (pendientes de revisión y "no clasificar").
CLASSIFICATIONS = {
    "classified": "product_family_id IS NOT NULL",
    "unclassified": "product_family_id IS NULL",
}
# Columnas con igualdad exacta: clave del filtro → columna de la tabla.
EQUALS = {
    "family_id": "product_family_id",
    "supplier": "supplier_name",
    "country": "origin_country",
    "tariff_code": "tariff_code",
}
KEYS = frozenset({*EQUALS, "from", "to", "hide_out_of_market", "classification"})


class InvalidFilter(PermanentError):
    pass


def where_clause(
    filter_params: Mapping[str, str],
) -> tuple[sql.Composed, dict[str, object]]:
    """Las condiciones del filtro (unidas con AND) y sus parámetros.

    Siempre empieza por la empresa: ninguna consulta sale sin organization_id.
    """
    unknown = set(filter_params) - KEYS
    if unknown:
        raise InvalidFilter(f"El filtro trae campos desconocidos: {sorted(unknown)}")
    conditions: list[sql.Composable] = [
        sql.SQL("organization_id = %(organization_id)s")
    ]
    params: dict[str, object] = {}
    for key, column in EQUALS.items():
        if value := filter_params.get(key):
            conditions.append(
                sql.SQL("{} = {}").format(sql.Identifier(column), sql.Placeholder(key))
            )
            params[key] = _id(value) if key == "family_id" else value
    if value := filter_params.get("from"):
        conditions.append(sql.SQL("declared_on >= %(from)s"))
        params["from"] = _date(value)
    if value := filter_params.get("to"):
        conditions.append(sql.SQL("declared_on <= %(to)s"))
        params["to"] = _date(value)
    if filter_params.get("hide_out_of_market") == CHECKED:
        conditions.append(sql.SQL("NOT out_of_market"))
    if value := filter_params.get("classification"):
        conditions.append(sql.SQL(_classification(value)))
    return sql.SQL(" AND ").join(conditions), params


def _id(value: str) -> int:
    if not value.isdigit():
        raise InvalidFilter(f"El filtro trae una subcategoría inválida: {value}")
    return int(value)


def _classification(value: str) -> str:
    if value not in CLASSIFICATIONS:
        raise InvalidFilter(f"El filtro trae una clasificación inválida: {value}")
    return CLASSIFICATIONS[value]


def _date(value: str) -> date:
    try:
        return date.fromisoformat(value)
    except ValueError as error:
        raise InvalidFilter(f"El filtro trae una fecha inválida: {value}") from error
