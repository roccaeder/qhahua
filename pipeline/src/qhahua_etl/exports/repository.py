"""Lo que el handler export lee y escribe en PostgreSQL.

- export_requests: el pedido (lo crea Rails; aquí solo cambia de estado).
- normalized_import_items con los nombres del catálogo: las filas del Excel.

Toda consulta filtra por organization_id.
"""

from collections.abc import Mapping
from dataclasses import dataclass
from typing import Any, Protocol

import polars as pl
import psycopg
from psycopg import sql
from psycopg.rows import TupleRow

from qhahua_etl.exports.records_filter import where_clause
from qhahua_etl.ingestion.veritrade import DECIMAL_TYPE


@dataclass(frozen=True, slots=True)
class ExportRequest:
    filter: Mapping[str, str]
    file_key: str


class ExportRequestRepository(Protocol):
    def start(self, organization_id: int, request_id: int) -> ExportRequest | None:
        """Pasa el pedido a processing; None si ya no está en queued."""
        ...

    def complete(
        self, organization_id: int, request_id: int, row_count: int
    ) -> None: ...

    def fail(self, organization_id: int, request_id: int) -> None: ...


class ExportRowRepository(Protocol):
    def rows(
        self, organization_id: int, filter_params: Mapping[str, str]
    ) -> pl.DataFrame: ...


START_SQL = """
UPDATE export_requests SET status = 'processing', updated_at = now()
 WHERE organization_id = %s AND id = %s AND status = 'queued'
RETURNING filter, file_key
"""
COMPLETE_SQL = """
UPDATE export_requests
   SET status = 'completed', row_count = %s, completed_at = now(), updated_at = now()
 WHERE organization_id = %s AND id = %s
"""
FAIL_SQL = """
UPDATE export_requests SET status = 'failed', updated_at = now()
 WHERE organization_id = %s AND id = %s
"""

# Las columnas que arma el Excel, en el orden de la consulta.
ROW_SCHEMA = pl.Schema(
    {
        "declared_on": pl.Date(),
        "commercial_description": pl.String(),
        "segment": pl.String(),
        "category": pl.String(),
        "subcategory": pl.String(),
        "classification_method": pl.String(),
        "out_of_market": pl.Boolean(),
        "supplier_name": pl.String(),
        "origin_country": pl.String(),
        "tariff_code": pl.String(),
        "quantity_1": DECIMAL_TYPE,
        "unit_1": pl.String(),
        "fob_usd": DECIMAL_TYPE,
        "cif_usd": DECIMAL_TYPE,
    }
)

# Segmento › Categoría › Subcategoría en la pantalla = categories ›
# subcategories › product_families en la base. Mismo orden que la pantalla.
ROWS_SQL = """
SELECT i.declared_on, i.commercial_description, c.name, s.name, f.name,
       i.classification_method, i.out_of_market, i.supplier_name,
       i.origin_country, i.tariff_code, i.quantity_1, i.unit_1, i.fob_usd, i.cif_usd
  FROM ({items}) i
  LEFT JOIN product_families f
    ON f.id = i.product_family_id AND f.organization_id = i.organization_id
  LEFT JOIN subcategories s
    ON s.id = f.subcategory_id AND s.organization_id = f.organization_id
  LEFT JOIN categories c
    ON c.id = s.category_id AND c.organization_id = s.organization_id
 ORDER BY COALESCE(i.declared_on, '-infinity'::date) DESC, i.id DESC
"""
ITEMS_SQL = "SELECT * FROM normalized_import_items WHERE {conditions}"


class PostgresExportRequestRepository:
    def __init__(self, connection: psycopg.Connection[TupleRow]) -> None:
        self._connection = connection

    def start(self, organization_id: int, request_id: int) -> ExportRequest | None:
        with self._connection.transaction():
            row = self._connection.execute(
                START_SQL, (organization_id, request_id)
            ).fetchone()
        if row is None:
            return None
        filter_params: dict[str, Any] = row[0]
        return ExportRequest(
            {key: str(value) for key, value in filter_params.items()}, row[1]
        )

    def complete(self, organization_id: int, request_id: int, row_count: int) -> None:
        with self._connection.transaction():
            self._connection.execute(
                COMPLETE_SQL, (row_count, organization_id, request_id)
            )

    def fail(self, organization_id: int, request_id: int) -> None:
        with self._connection.transaction():
            self._connection.execute(FAIL_SQL, (organization_id, request_id))


class PostgresExportRowRepository:
    def __init__(self, connection: psycopg.Connection[TupleRow]) -> None:
        self._connection = connection

    def rows(
        self, organization_id: int, filter_params: Mapping[str, str]
    ) -> pl.DataFrame:
        conditions, params = where_clause(filter_params)
        items = sql.SQL(ITEMS_SQL).format(conditions=conditions)
        query = sql.SQL(ROWS_SQL).format(items=items)
        found = self._connection.execute(
            query, {"organization_id": organization_id, **params}
        ).fetchall()
        return pl.DataFrame(found, schema=ROW_SCHEMA, orient="row")
