from datetime import date
from decimal import Decimal

import polars as pl

from qhahua_etl.catalog.models import Catalog, Decision, Rule
from qhahua_etl.ingestion.enrichment import enrich, reclassify
from qhahua_etl.ingestion.items import PostgresItemRepository
from qhahua_etl.ingestion.veritrade import type_rows
from tests.catalog_seed import CatalogSeed
from tests.conftest import Connection, add_batch
from tests.ingestion.veritrade_file import VALID_TEXT, sheet


def rows_for(family_id: int, *changes: dict[str, str | None]) -> pl.DataFrame:
    rows = type_rows(sheet(*(VALID_TEXT | change for change in changes)), 5)
    catalog = Catalog(rules=(Rule("termo", family_id),), materials=(), brands=())
    return enrich(rows, catalog)


def count(db: Connection, batch_id: int) -> int:
    row = db.execute(
        "SELECT count(*) FROM normalized_import_items WHERE import_batch_id = %s",
        (batch_id,),
    ).fetchone()
    assert row is not None
    return int(row[0])


def test_loads_every_row_with_exact_amounts_and_its_errors(
    db: Connection, seed: CatalogSeed
) -> None:
    organization_id = seed.organization("Andes Hogar")
    family_id = seed.family(organization_id, "Termo")
    batch_id = add_batch(db, organization_id)
    rows = rows_for(family_id, {"U$ FOB Tot": "106.43"}, {"Fecha": "fecha rota"})

    PostgresItemRepository(db).replace(organization_id, batch_id, rows)

    loaded = db.execute(
        "SELECT excel_row, period_month, fob_usd, product_family_id,"
        " classification_method, candidate_family_ids, row_errors"
        " FROM normalized_import_items WHERE import_batch_id = %s ORDER BY excel_row",
        (batch_id,),
    ).fetchall()
    assert loaded == [
        (7, date(2026, 1, 1), Decimal("106.430000"), family_id, "rule", [], []),
        (
            8,
            None,
            Decimal("106.430000"),
            family_id,
            "rule",
            [],
            [{"column": "Fecha", "message": "no es una fecha", "value": "fecha rota"}],
        ),
    ]


def test_loading_the_same_batch_again_does_not_duplicate(
    db: Connection, seed: CatalogSeed
) -> None:
    organization_id = seed.organization("Andes Hogar")
    family_id = seed.family(organization_id, "Termo")
    batch_id = add_batch(db, organization_id)
    repository = PostgresItemRepository(db)

    repository.replace(organization_id, batch_id, rows_for(family_id, {}, {}))
    repository.replace(organization_id, batch_id, rows_for(family_id, {}, {}, {}))

    assert count(db, batch_id) == 3


def test_replacing_a_batch_keeps_other_batches_and_organizations(
    db: Connection, seed: CatalogSeed
) -> None:
    owner = seed.organization("Andes Hogar")
    other = seed.organization("Pacifico Menaje")
    owner_family = seed.family(owner, "Termo")
    other_family = seed.family(other, "Termo")
    batch_id = add_batch(db, owner)
    sibling_batch = add_batch(db, owner)
    other_batch = add_batch(db, other)
    repository = PostgresItemRepository(db)
    repository.replace(owner, sibling_batch, rows_for(owner_family, {}))
    repository.replace(other, other_batch, rows_for(other_family, {}))

    repository.replace(owner, batch_id, rows_for(owner_family, {}))
    repository.replace(other, batch_id, rows_for(other_family))

    assert (count(db, batch_id), count(db, sibling_batch), count(db, other_batch)) == (
        1,
        1,
        1,
    )


def test_reclassification_updates_only_the_rows_of_the_organization(
    db: Connection, seed: CatalogSeed
) -> None:
    owner = seed.organization("Andes Hogar")
    other = seed.organization("Pacifico Menaje")
    termo = seed.family(owner, "Termo")
    jarra = seed.family(owner, "Jarra")
    other_termo = seed.family(other, "Termo")
    batch_id = add_batch(db, owner)
    other_batch = add_batch(db, other)
    repository = PostgresItemRepository(db)
    repository.replace(owner, batch_id, rows_for(termo, {}))
    repository.replace(other, other_batch, rows_for(other_termo, {}))
    catalog = Catalog(rules=(Rule("termo", jarra),), materials=(), brands=())

    loaded = repository.load(owner)
    repository.update(owner, reclassify(loaded, catalog))

    assert loaded.select("import_batch_id", "fob_usd").rows() == [
        (batch_id, Decimal("106.430000"))
    ]
    families = db.execute(
        "SELECT organization_id, product_family_id FROM normalized_import_items"
        " WHERE import_batch_id IN (%s, %s) ORDER BY organization_id",
        (batch_id, other_batch),
    ).fetchall()
    assert families == [(owner, jarra), (other, other_termo)]


def test_reclassification_saves_the_out_of_market_mark_and_keeps_the_row(
    db: Connection, seed: CatalogSeed
) -> None:
    organization_id = seed.organization("Andes Hogar")
    termo = seed.family(organization_id, "Termo")
    batch_id = add_batch(db, organization_id)
    repository = PostgresItemRepository(db)
    repository.replace(organization_id, batch_id, rows_for(termo, {}))
    loaded = repository.load(organization_id)
    description = loaded["commercial_description"][0]
    catalog = Catalog(
        rules=(),
        materials=(),
        brands=(),
        decisions=(Decision(description, termo, out_of_market=True),),
    )

    repository.update(organization_id, reclassify(loaded, catalog))

    row = db.execute(
        "SELECT out_of_market, product_family_id, fob_usd FROM normalized_import_items"
        " WHERE import_batch_id = %s",
        (batch_id,),
    ).fetchone()
    assert row == (True, termo, Decimal("106.430000"))
