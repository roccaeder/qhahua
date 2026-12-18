from collections.abc import Mapping
from datetime import date
from decimal import Decimal

import polars as pl
import pytest

from qhahua_etl.catalog.models import Brand, Catalog, Decision, Material, Rule
from qhahua_etl.ingestion.enrichment import (
    OUTLIER_MIN_GROUP,
    enrich,
    reclassify,
)
from qhahua_etl.ingestion.items import LOADED_SCHEMA
from qhahua_etl.ingestion.veritrade import type_rows
from tests.ingestion.veritrade_file import VALID_TEXT, sheet

TERMO, JARRA, OTRO_TERMO = 1, 2, 3
CATALOG = Catalog(
    rules=(Rule("termo", TERMO), Rule("jarra", JARRA)),
    materials=(Material(5, "acero"),),
    brands=(Brand(9, "kallpa"),),
)


def enriched(
    *changes: Mapping[str, str | None], catalog: Catalog = CATALOG
) -> pl.DataFrame:
    rows = type_rows(sheet(*({**VALID_TEXT, **change} for change in changes)), 5)
    return enrich(rows, catalog)


# ── Descripción ───────────────────────────────────────────────────────────


def test_classifies_and_reads_attributes_of_the_description() -> None:
    row = enriched({"Descripcion Comercial": "TERMO DE ACERO 500 ML KALLPA"}).row(
        0, named=True
    )

    assert row["product_family_id"] == TERMO
    assert row["classification_method"] == "rule"
    assert row["classification_confidence"] == 1.0
    assert row["review_reason"] is None
    assert row["capacity_ml"] == Decimal(500)
    assert row["material_id"] == 5
    assert row["brand_id"] == 9
    assert row["ambiguous_attributes"] == []


def test_a_description_without_a_rule_keeps_its_review_reason() -> None:
    row = enriched({"Descripcion Comercial": "BOLIGRAFO AZUL"}).row(0, named=True)

    assert row["product_family_id"] is None
    assert row["review_reason"] == "unclassified"


def test_descriptions_without_a_rule_are_grouped() -> None:
    rows = enriched(
        {"Descripcion Comercial": "ALINEADOR DENTAL, KIT INICIAL"},
        {"Descripcion Comercial": "ALINEADOR DENTAL, KIT REFUERZO"},
        {"Descripcion Comercial": "TERMO DE ACERO 500 ML"},
    )

    aligner, other_aligner, termo = rows.iter_rows(named=True)
    assert aligner["description_group"] == other_aligner["description_group"]
    assert aligner["classification_method"] == "group"
    assert aligner["review_reason"] == "unclassified"
    assert termo["description_group"] is None
    assert termo["classification_method"] == "rule"


def test_a_tie_between_families_is_ambiguous_with_its_candidates() -> None:
    catalog = Catalog(
        rules=(Rule("termo", TERMO), Rule("termo", OTRO_TERMO)),
        materials=(),
        brands=(),
    )

    row = enriched({}, catalog=catalog).row(0, named=True)

    assert row["review_reason"] == "ambiguous"
    assert row["candidate_family_ids"] == [TERMO, OTRO_TERMO]


def test_an_empty_description_is_loaded_unclassified() -> None:
    rows = enriched({"Descripcion Comercial": None})

    assert rows["review_reason"].to_list() == ["unclassified"]
    assert rows["errors"].to_list()[0] == [
        {"column": "Descripcion Comercial", "message": "falta", "value": None}
    ]


def test_keeps_every_row_in_its_order() -> None:
    descriptions = ["JARRA", "TERMO", "BOLIGRAFO", "TERMO", "JARRA"]

    rows = enriched(*({"Descripcion Comercial": text} for text in descriptions))

    assert rows["excel_row"].to_list() == [7, 8, 9, 10, 11]
    assert rows["product_family_id"].to_list() == [JARRA, TERMO, None, TERMO, JARRA]


# ── Periodo y costo puesto ────────────────────────────────────────────────


def test_period_month_is_the_first_day_of_the_month() -> None:
    rows = enriched({"Fecha": "2026-01-29 00:00:00"}, {"Fecha": "fecha rota"})

    assert rows["period_month"].to_list() == [date(2026, 1, 1), None]
    assert rows.height == 2


def test_landed_unit_cost_adds_duties_but_not_igv_nor_ipm() -> None:
    row = enriched(
        {
            "U$ CIF Tot": "110.01",
            "Ad Valorem": "6.6",
            "AntiDumping": "1",
            "IGV": "20.99",
            "IPM": "2.33",
            "Qty 1": "5",
        }
    ).row(0, named=True)

    # (110.01 + 6.6 + 1) / 5
    assert row["landed_unit_usd"] == Decimal("23.522")


def test_landed_unit_cost_rounds_half_up_to_six_decimals() -> None:
    row = enriched({"U$ CIF Tot": "10", "Qty 1": "3"}).row(0, named=True)

    assert row["landed_unit_usd"] == Decimal("3.333333")


@pytest.mark.parametrize("quantity", ["0", None])
def test_landed_unit_cost_is_empty_without_quantity(quantity: str | None) -> None:
    row = enriched({"Qty 1": quantity}).row(0, named=True)

    assert row["landed_unit_usd"] is None


# ── Precio atípico ────────────────────────────────────────────────────────


def priced(
    fob: str, unit: str = "U", description: str = "TERMO"
) -> dict[str, str | None]:
    return {
        "U$ FOB Tot": fob,
        "Qty 1": "1",
        "Und 1": unit,
        "Descripcion Comercial": description,
    }


def test_marks_unit_prices_far_from_the_family_median() -> None:
    rows = enriched(*(priced(fob) for fob in ["10", "11", "9", "10", "31", "3"]))

    assert rows["is_outlier"].to_list() == [False, False, False, False, True, True]


def test_a_small_group_has_no_outliers() -> None:
    fobs = ["10"] * (OUTLIER_MIN_GROUP - 2) + ["1000"]

    rows = enriched(*(priced(fob) for fob in fobs))

    assert not rows["is_outlier"].any()


def test_compares_only_within_the_same_unit() -> None:
    per_unit = [priced("10") for _ in range(OUTLIER_MIN_GROUP)]
    per_kilo = [priced("1000", unit="KG") for _ in range(OUTLIER_MIN_GROUP)]

    rows = enriched(*per_unit, *per_kilo)

    assert not rows["is_outlier"].any()


def test_unclassified_rows_are_never_outliers() -> None:
    fobs = ["10"] * OUTLIER_MIN_GROUP + ["1000"]

    rows = enriched(*(priced(fob, description="BOLIGRAFO") for fob in fobs))

    assert not rows["is_outlier"].any()


# ── Reclasificación ───────────────────────────────────────────────────────


def loaded(*rows: tuple[int, str, str]) -> pl.DataFrame:
    """Filas ya cargadas: (lote, descripción, FOB) con 1 unidad cada una."""
    return pl.DataFrame(
        [
            (index, batch, description, Decimal(fob), Decimal(1), "U")
            for index, (batch, description, fob) in enumerate(rows, start=1)
        ],
        schema=LOADED_SCHEMA,
        orient="row",
    )


def test_reclassify_remembers_the_decisions_of_the_review() -> None:
    catalog = Catalog(
        rules=(),
        materials=(),
        brands=(),
        decisions=(Decision("ALINEADOR DENTAL, KIT", JARRA),),
    )

    row = reclassify(loaded((1, "alineador dental kit", "10")), catalog).row(
        0, named=True
    )

    assert row["product_family_id"] == JARRA
    assert row["classification_method"] == "manual"
    assert row["review_reason"] is None
    assert row["description_group"] is None


def test_a_dismissed_description_is_left_without_family_and_without_group() -> None:
    catalog = Catalog(
        rules=(),
        materials=(),
        brands=(),
        decisions=(Decision("REPUESTO SUELTO", None),),
    )

    rows = reclassify(
        loaded((1, "Repuesto suelto", "10"), (1, "REPUESTO SUELTO", "20")), catalog
    )

    assert rows.select(
        "product_family_id",
        "classification_method",
        "review_reason",
        "description_group",
    ).unique().rows() == [(None, "manual", None, None)]


def test_an_out_of_market_description_stays_classified_and_is_marked() -> None:
    catalog = Catalog(
        rules=(),
        materials=(),
        brands=(),
        decisions=(Decision("TERMO ESCOLAR", JARRA, out_of_market=True),),
    )

    rows = reclassify(
        loaded((1, "Termo escolar", "10"), (1, "ALINEADOR DENTAL", "20")), catalog
    )

    assert rows.select("product_family_id", "fob_usd", "out_of_market").rows() == [
        (JARRA, Decimal("10"), True),
        (None, Decimal("20"), False),
    ]


def test_reclassify_looks_for_odd_prices_within_each_batch() -> None:
    usual = [(1, "TERMO", "1")] * (OUTLIER_MIN_GROUP - 1)

    rows = reclassify(loaded(*usual, (1, "TERMO", "10"), (2, "TERMO", "10")), CATALOG)

    assert rows["is_outlier"].to_list() == [False] * (OUTLIER_MIN_GROUP - 1) + [
        True,
        False,
    ]
    assert rows["id"].to_list() == list(range(1, OUTLIER_MIN_GROUP + 2))
