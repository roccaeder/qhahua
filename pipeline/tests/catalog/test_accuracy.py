from decimal import Decimal
from pathlib import Path

import pytest

from qhahua_etl.catalog.accuracy import (
    ClassifiedRow,
    format_report,
    load_labels,
    load_rows,
    main,
    measure,
)
from tests.catalog_seed import CatalogSeed
from tests.conftest import Connection, add_batch

LABELS = {
    "TERMO ACERO 500ML": "Termo",
    "Botella Térmica 1L": "botella termica",
    "CAJA ORGANIZADORA": "Caja organizadora",
}


def row(
    description: str, family: str | None, method: str | None, fob: str
) -> ClassifiedRow:
    return ClassifiedRow(description, family, method, Decimal(fob))


def test_measures_by_rows_and_by_fob_overall_and_per_method() -> None:
    rows = [
        row("TERMO ACERO 500ML", "Termo", "rule", "100"),
        row("TERMO ACERO 500ML", "Termo", "rule", "100"),
        row("botella termica 1l", "Botella térmica", "similarity", "50"),
        row("CAJA ORGANIZADORA", "Termo", "group", "750"),
        row("SIN ETIQUETA", "Termo", "rule", "999"),
    ]

    report = measure(LABELS, rows)

    assert (report.total.rows, report.total.correct_rows) == (4, 3)
    assert report.total.by_rows == Decimal("0.75")
    assert report.total.by_fob == Decimal("0.25")
    assert {name: tally.by_rows for name, tally in report.by_method.items()} == {
        "rule": Decimal(1),
        "similarity": Decimal(1),
        "group": Decimal(0),
    }
    assert report.missing == []


def test_an_unclassified_row_is_wrong_and_unknown_labels_are_reported() -> None:
    report = measure(LABELS, [row("CAJA ORGANIZADORA", None, None, "10")])

    assert report.by_method["sin clasificar"].correct_rows == 0
    assert report.missing == ["Botella Térmica 1L", "TERMO ACERO 500ML"]
    assert "2 etiquetas no aparecen" in format_report(report)


def test_reads_the_labels_csv_skipping_rows_without_family(tmp_path: Path) -> None:
    path = tmp_path / "etiquetas.csv"
    path.write_text(
        "﻿descripcion,subcategoria\nTERMO ACERO,Termo \nVASO,\n", encoding="utf-8"
    )

    assert load_labels(path) == {"TERMO ACERO": "Termo"}


def test_reads_what_the_system_gave_to_each_row_of_the_organization(
    db: Connection, seed: CatalogSeed
) -> None:
    organization_id = seed.organization("Andes Hogar")
    other = seed.organization("Pacifico Menaje")
    family = seed.family(organization_id, "Termo")
    for owner, description, family_id, method in [
        (organization_id, "TERMO ACERO", family, "rule"),
        (organization_id, None, None, None),
        (other, "AJENO", None, None),
    ]:
        db.execute(
            "INSERT INTO normalized_import_items (organization_id, import_batch_id,"
            " excel_row, commercial_description, product_family_id,"
            " classification_method, fob_usd, created_at, updated_at)"
            " VALUES (%s, %s, 7, %s, %s, %s, 10, now(), now())",
            (owner, add_batch(db, owner), description, family_id, method),
        )

    rows = load_rows(db, "andes-hogar")

    assert sorted(rows, key=lambda r: r.description) == [
        ClassifiedRow("", None, None, Decimal(10)),
        ClassifiedRow("TERMO ACERO", "Termo", "rule", Decimal(10)),
    ]


def test_main_needs_the_organization(tmp_path: Path) -> None:
    with pytest.raises(SystemExit):
        main([str(tmp_path / "etiquetas.csv")])
