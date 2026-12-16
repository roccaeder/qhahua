"""Carga las filas de un lote en normalized_import_items (la tabla la crea Rails).

Una carga reemplaza todas las filas del lote en una sola transacción: primero
las borra y después las inserta con COPY. Recargar el mismo lote no duplica.
La reclasificación lee las filas de la empresa y actualiza solo su clasificación.
"""

from collections.abc import Iterator
from typing import Protocol

import polars as pl
import psycopg
from psycopg import sql
from psycopg.rows import TupleRow
from psycopg.types.json import Jsonb

from qhahua_etl.ingestion.veritrade import COLUMNS, DECIMAL_TYPE, ERRORS, EXCEL_ROW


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
    "out_of_market",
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


class ClassifiedItemRepository(Protocol):
    def load(self, organization_id: int) -> pl.DataFrame: ...

    def update(self, organization_id: int, rows: pl.DataFrame) -> None: ...


# Lo que la reclasificación necesita de cada fila ya cargada.
LOADED_SCHEMA = pl.Schema(
    {
        "id": pl.Int64(),
        "import_batch_id": pl.Int64(),
        "commercial_description": pl.String(),
        "fob_usd": DECIMAL_TYPE,
        "quantity_1": DECIMAL_TYPE,
        "unit_1": pl.String(),
    }
)

# Lo que la reclasificación cambia en cada fila.
RECLASSIFIED_COLUMNS: tuple[str, ...] = (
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
    "out_of_market",
    "is_outlier",
)

LOAD_SQL = sql.SQL(
    "SELECT {columns} FROM normalized_import_items"
    " WHERE organization_id = %(organization_id)s ORDER BY id"
).format(columns=sql.SQL(", ").join(map(sql.Identifier, LOADED_SCHEMA)))

UPDATE_SQL = sql.SQL(
    "UPDATE normalized_import_items SET {assignments}, updated_at = now()"
    " WHERE organization_id = %(organization_id)s AND id = %(id)s"
).format(
    assignments=sql.SQL(", ").join(
        sql.SQL("{} = {}").format(sql.Identifier(column), sql.Placeholder(column))
        for column in RECLASSIFIED_COLUMNS
    )
)


class PostgresItemRepository:
    def __init__(self, connection: psycopg.Connection[TupleRow]) -> None:
        self._connection = connection

    def load(self, organization_id: int) -> pl.DataFrame:
        rows = self._connection.execute(
            LOAD_SQL, {"organization_id": organization_id}
        ).fetchall()
        return pl.DataFrame(rows, schema=LOADED_SCHEMA, orient="row")

    def update(self, organization_id: int, rows: pl.DataFrame) -> None:
        params = [
            {"organization_id": organization_id, **row}
            for row in rows.select("id", *RECLASSIFIED_COLUMNS).iter_rows(named=True)
        ]
        with self._connection.transaction(), self._connection.cursor() as cursor:
            cursor.executemany(UPDATE_SQL, params)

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
