"""Crea catálogo en la base de prueba con SQL, como lo haría Rails."""

import psycopg
from psycopg.rows import TupleRow

Connection = psycopg.Connection[TupleRow]


class CatalogSeed:
    """Crea filas de catálogo con SQL, como lo haría Rails."""

    def __init__(self, db: Connection) -> None:
        self.db = db

    def organization(self, name: str) -> int:
        return self._insert(
            "organizations", name=name, slug=name.lower().replace(" ", "-")
        )

    def family(self, organization_id: int, name: str) -> int:
        category = self._insert(
            "categories", organization_id=organization_id, name=f"Cat {name}"
        )
        subcategory = self._insert(
            "subcategories",
            organization_id=organization_id,
            category_id=category,
            name=f"Sub {name}",
        )
        unit = self._insert(
            "units", organization_id=organization_id, name=f"U {name}", symbol=name
        )
        return self._insert(
            "product_families",
            organization_id=organization_id,
            subcategory_id=subcategory,
            unit_id=unit,
            name=name,
        )

    def rule(self, organization_id: int, keywords: str, family_id: int) -> int:
        return self._insert(
            "classification_rules",
            organization_id=organization_id,
            product_family_id=family_id,
            name=keywords,
            match_key=keywords,
        )

    def material(self, organization_id: int, name: str) -> int:
        return self._insert("materials", organization_id=organization_id, name=name)

    def brand(self, organization_id: int, name: str) -> int:
        return self._insert("brands", organization_id=organization_id, name=name)

    def decision(
        self,
        organization_id: int,
        description: str,
        family_id: int | None,
        *,
        out_of_market: bool = False,
    ) -> int:
        user = self._insert(
            "users",
            email_address=f"revision-{organization_id}-{description}@example.com",
            password_digest="x",
        )
        return self._insert(
            "description_decisions",
            organization_id=organization_id,
            description=description,
            product_family_id=family_id,
            decided_by_id=user,
            out_of_market=out_of_market,
        )

    def _insert(self, table: str, **values: str | int | None) -> int:
        columns = [*values, "created_at", "updated_at"]
        query = psycopg.sql.SQL(
            "INSERT INTO {table} ({columns}) VALUES ({values}, now(), now()) "
            "RETURNING id"
        ).format(
            table=psycopg.sql.Identifier(table),
            columns=psycopg.sql.SQL(", ").join(map(psycopg.sql.Identifier, columns)),
            values=psycopg.sql.SQL(", ").join(psycopg.sql.Placeholder() * len(values)),
        )
        row = self.db.execute(query, tuple(values.values())).fetchone()
        assert row is not None
        return int(row[0])
