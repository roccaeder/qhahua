"""Carga las filas de un lote en normalized_import_items (la tabla la crea Rails).

Una carga reemplaza todas las filas del lote en una sola transacción: primero
las borra y después las inserta con COPY. Recargar el mismo lote no duplica.
"""

from collections.abc import Iterator
from typing import Protocol

import polars as pl
import psycopg
from psycopg import sql
from psycopg.rows import TupleRow
from psycopg.types.json import Jsonb

from qhahua_etl.ingestion.veritrade import COLUMNS, ERRORS, EXCEL_ROW


class ItemRepository(Protocol):
    def replace(
        self, organization_id: int, batch_id: int, rows: pl.DataFrame
    ) -> None: ...


# Columnas del DataFrame enriquecido, en el orden del COPY.
ITEM_COLUMNS: tuple[str, ...] = (
    EXCEL_ROW,
    "period_month",
    *(column.name for column in COLUMNS),
    "landed_unit_usd",
    "capacity_ml",
    "material_id",
    "brand_id",
    "ambiguous_attributes",
    "product_family_id",
    "classification_confidence",
    "classification_method",
    "review_reason",
    "candidate_family_ids",
    "description_group",
    "is_outlier",
)
TABLE_COLUMNS = ("organization_id", "import_batch_id", *ITEM_COLUMNS, "row_errors")

DELETE_SQL = """
DELETE FROM normalized_import_items
 WHERE organization_id = %(organization_id)s AND import_batch_id = %(batch_id)s
"""

COPY_SQL = sql.SQL("COPY normalized_import_items ({columns}) FROM STDIN").format(
    columns=sql.SQL(", ").join(map(sql.Identifier, TABLE_COLUMNS))
)


class PostgresItemRepository:
    def __init__(self, connection: psycopg.Connection[TupleRow]) -> None:
        self._connection = connection

    def replace(self, organization_id: int, batch_id: int, rows: pl.DataFrame) -> None:
        with self._connection.transaction(), self._connection.cursor() as cursor:
            cursor.execute(
                DELETE_SQL, {"organization_id": organization_id, "batch_id": batch_id}
            )
            with cursor.copy(COPY_SQL) as copy:
                for values in _copy_rows(organization_id, batch_id, rows):
                    copy.write_row(values)


def _copy_rows(
    organization_id: int, batch_id: int, rows: pl.DataFrame
) -> Iterator[tuple[object, ...]]:
    selected = rows.select(*ITEM_COLUMNS, ERRORS)
    for *values, errors in selected.iter_rows():
        yield (organization_id, batch_id, *values, Jsonb(errors))
