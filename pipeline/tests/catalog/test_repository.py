import pytest

from qhahua_etl.catalog import (
    Brand,
    Catalog,
    CatalogRepository,
    Decision,
    Family,
    Material,
    PostgresCatalogRepository,
    Rule,
)
from tests.catalog_seed import CatalogSeed
from tests.conftest import Connection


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
        families=(Family(termo, "Sub Termo Termo"),),
    )


def test_loads_the_decisions_made_in_the_review(
    db: Connection, seed: CatalogSeed
) -> None:
    org = seed.organization("Andes Uno")
    termo = seed.family(org, "Termo")
    seed.decision(org, "TERMO KIT, 500 ML", termo)

    catalog = PostgresCatalogRepository(db).load(org)

    assert catalog.decisions == (Decision("TERMO KIT, 500 ML", termo),)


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
    seed.decision(other, "JARRA DE VIDRIO", seed.family(other, "Vaso"))

    catalog = PostgresCatalogRepository(db).load(own)

    assert catalog.decisions == ()
    assert [rule.keywords for rule in catalog.rules] == ["termo"]
    assert [material.name for material in catalog.materials] == ["Vidrio"]
    assert [brand.name for brand in catalog.brands] == ["Kallpa"]
    assert [family.name for family in catalog.families] == ["Sub Termo Termo"]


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


def test_loads_a_decision_without_family(db: Connection, seed: CatalogSeed) -> None:
    org = seed.organization("Andes Uno")
    seed.decision(org, "REPUESTO SUELTO", None)

    catalog = PostgresCatalogRepository(db).load(org)

    assert catalog.decisions == (Decision("REPUESTO SUELTO", None),)


def test_loads_the_out_of_market_mark_of_a_decision(
    db: Connection, seed: CatalogSeed
) -> None:
    org = seed.organization("Andes Uno")
    termo = seed.family(org, "Termo")
    seed.decision(org, "TERMO ESCOLAR", termo, out_of_market=True)

    catalog = PostgresCatalogRepository(db).load(org)

    assert catalog.decisions == (Decision("TERMO ESCOLAR", termo, out_of_market=True),)
