import psycopg
import pytest
from psycopg.rows import TupleRow

from qhahua_etl.catalog import (
    Brand,
    Catalog,
    CatalogRepository,
    Material,
    PostgresCatalogRepository,
    Rule,
)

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

    def _insert(self, table: str, **values: str | int) -> int:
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


@pytest.fixture
def seed(db: Connection) -> CatalogSeed:
    return CatalogSeed(db)


def test_loads_rules_materials_and_brands_of_the_organization(
    db: Connection, seed: CatalogSeed
) -> None:
    org = seed.organization("Andes Uno")
    termo = seed.family(org, "Termo")
    seed.rule(org, "termo", termo)
    seed.rule(org, "termo de comida", termo)
    glass = seed.material(org, "Vidrio")
    steel = seed.material(org, "Acero inoxidable")
    kallpa = seed.brand(org, "Kallpa")

    catalog = PostgresCatalogRepository(db).load(org)

    assert catalog == Catalog(
        rules=(Rule("termo", termo), Rule("termo de comida", termo)),
        materials=(Material(steel, "Acero inoxidable"), Material(glass, "Vidrio")),
        brands=(Brand(kallpa, "Kallpa"),),
    )


def test_an_organization_never_sees_another_organizations_catalog(
    db: Connection, seed: CatalogSeed
) -> None:
    own = seed.organization("Andes Uno")
    other = seed.organization("Andes Dos")
    seed.rule(own, "termo", seed.family(own, "Termo"))
    seed.material(own, "Vidrio")
    seed.brand(own, "Kallpa")
    seed.rule(other, "jarra", seed.family(other, "Jarra"))
    seed.material(other, "Cerámica")
    seed.brand(other, "Wayra")

    catalog = PostgresCatalogRepository(db).load(own)

    assert [rule.keywords for rule in catalog.rules] == ["termo"]
    assert [material.name for material in catalog.materials] == ["Vidrio"]
    assert [brand.name for brand in catalog.brands] == ["Kallpa"]


def test_an_organization_without_catalog_gets_it_empty(
    db: Connection, seed: CatalogSeed
) -> None:
    org = seed.organization("Andes Vacia")

    assert PostgresCatalogRepository(db).load(org) == Catalog((), (), ())


def test_the_catalog_cannot_be_changed_by_the_worker() -> None:
    rule = Rule("termo", 1)

    with pytest.raises(AttributeError):
        rule.keywords = "otro"  # type: ignore[misc]


def test_the_postgres_repository_satisfies_the_protocol(db: Connection) -> None:
    repository: CatalogRepository = PostgresCatalogRepository(db)

    assert repository.load(-1) == Catalog((), (), ())
