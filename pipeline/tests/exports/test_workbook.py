import zipfile
from datetime import date
from decimal import Decimal
from pathlib import Path

import polars as pl

from qhahua_etl.exports.repository import ROW_SCHEMA
from qhahua_etl.exports.workbook import HEADERS, MONEY_FORMAT, SHEET, write_workbook

ROW = (
    date(2026, 3, 5),
    "TERMO ACERO 500 ML",
    "Menaje",
    "Termos",
    "Termo",
    "manual",
    True,
    "Proveedor Uno",
    "CHINA",
    "9617001000",
    Decimal("1200.5"),
    "U",
    Decimal("106.43"),
    Decimal("0.1"),
)
UNCLASSIFIED = (None, "SIN FECHA", None, None, None, None, False, *[None] * 7)


def rows(*values: tuple[object, ...]) -> pl.DataFrame:
    return pl.DataFrame(list(values), schema=ROW_SCHEMA, orient="row")


def write(tmp_path: Path, frame: pl.DataFrame) -> Path:
    path = tmp_path / "registros.xlsx"
    write_workbook(frame, path)
    return path


def read(path: Path) -> pl.DataFrame:
    return pl.read_excel(path, sheet_name=SHEET)


def test_spanish_headers_in_the_screen_order(tmp_path: Path) -> None:
    assert read(write(tmp_path, rows(ROW))).columns == list(HEADERS.values())


def test_amounts_are_numbers_with_two_decimals(tmp_path: Path) -> None:
    path = write(tmp_path, rows(ROW))

    row = read(path).row(0, named=True)
    with zipfile.ZipFile(path) as workbook:
        styles = workbook.read("xl/styles.xml").decode()

    assert (row["FOB (US$)"], row["CIF (US$)"]) == (106.43, 0.1)
    assert f'formatCode="{MONEY_FORMAT}"' in styles


def test_catalog_method_and_mark_are_readable(tmp_path: Path) -> None:
    row = read(write(tmp_path, rows(ROW))).row(0, named=True)

    assert [row[HEADERS[key]] for key in ("segment", "category", "subcategory")] == [
        "Menaje",
        "Termos",
        "Termo",
    ]
    assert row["Método de clasificación"] == "Revisión"
    assert row["Fuera de mercado"] == "Sí"


def test_an_unclassified_row_has_empty_catalog_and_method(tmp_path: Path) -> None:
    row = read(write(tmp_path, rows(ROW, UNCLASSIFIED))).row(1, named=True)

    assert row["Descripción comercial"] == "SIN FECHA"
    assert row["Subcategoría"] is None
    assert row["Método de clasificación"] is None
    assert row["Fuera de mercado"] == "No"


def test_without_rows_the_file_has_only_the_headers(tmp_path: Path) -> None:
    assert read(write(tmp_path, rows())).is_empty()
