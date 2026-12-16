"""Lee el catálogo de una empresa directamente de PostgreSQL, sin pasar por Rails.

Toda consulta filtra por `organization_id`: una empresa nunca ve el catálogo
de otra. El worker no escribe en estas tablas; las administra Rails.
"""

from typing import Protocol

import psycopg
from psycopg import sql
from psycopg.rows import TupleRow, class_row

from qhahua_etl.catalog.models import (
    Brand,
    Catalog,
    Decision,
    Family,
    Material,
    Rule,
)


class CatalogRepository(Protocol):
    def load(self, organization_id: int) -> Catalog: ...


RULES_SQL = sql.SQL(
    "SELECT match_key AS keywords, product_family_id FROM classification_rules "
    "WHERE organization_id = %s ORDER BY id"
)
MATERIALS_SQL = sql.SQL(
    "SELECT id, name FROM materials WHERE organization_id = %s ORDER BY name, id"
)
BRANDS_SQL = sql.SQL(
    "SELECT id, name FROM brands WHERE organization_id = %s ORDER BY name, id"
)
FAMILIES_SQL = sql.SQL(
    "SELECT f.id, s.name || ' ' || f.name AS name FROM product_families f "
    "JOIN subcategories s ON s.id = f.subcategory_id "
    "AND s.organization_id = f.organization_id "
    "WHERE f.organization_id = %s ORDER BY f.id"
)
DECISIONS_SQL = sql.SQL(
    "SELECT description, product_family_id, out_of_market FROM description_decisions "
    "WHERE organization_id = %s ORDER BY id"
)


class PostgresCatalogRepository:
    def __init__(self, connection: psycopg.Connection[TupleRow]) -> None:
        self._connection = connection

    def load(self, organization_id: int) -> Catalog:
        return Catalog(
            rules=self._fetch(RULES_SQL, Rule, organization_id),
            materials=self._fetch(MATERIALS_SQL, Material, organization_id),
            brands=self._fetch(BRANDS_SQL, Brand, organization_id),
            families=self._fetch(FAMILIES_SQL, Family, organization_id),
            decisions=self._fetch(DECISIONS_SQL, Decision, organization_id),
        )

    def _fetch[T](
        self, query: sql.SQL, row_type: type[T], organization_id: int
    ) -> tuple[T, ...]:
        with self._connection.cursor(row_factory=class_row(row_type)) as cursor:
            cursor.execute(query, (organization_id,))
            return tuple(cursor.fetchall())
