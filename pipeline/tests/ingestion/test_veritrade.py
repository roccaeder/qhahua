from datetime import date
from decimal import Decimal
from pathlib import Path
from typing import Any

import polars as pl
import pytest

from qhahua_etl.ingestion.veritrade import (
    COLUMNS,
    NotAVeritradeFile,
    read_header,
    read_veritrade,
    type_rows,
)
from tests.ingestion.veritrade_file import (
    HEADERS,
    VALID_ROW,
    VALID_TEXT,
    sheet,
    write_veritrade,
)

TOP_ROWS: list[list[str | None]] = [
    ["PERU - IMPORTACIONES", None],
    ["[Importador] ANDES HOGAR S.A.C.", None],
    ["Período: DE ENE.-2023 A NOV.-2026", None],
    ["Registros: 3.750", None],
    [None, None],
    ["Partida Aduanera", "Descripcion de la Partida Aduanera"],
]

DESCRIPTIONS_ALLOWED_EMPTY = (
    "Descripcion de la Partida Aduanera",
    "Descripcion2",
    "Descripcion3",
    "Descripcion4",
    "Descripcion5",
)


# ── Cabecera ──────────────────────────────────────────────────────────────


def test_reads_period_declared_rows_and_where_the_table_starts() -> None:
    header = read_header(TOP_ROWS)

    assert header.period_from == date(2023, 1, 1)
    assert header.period_to == date(2026, 11, 30)
    assert header.declared_rows == 3750
    assert header.columns_row == 5


@pytest.mark.parametrize(
    ("period", "expected"),
    [
        ("DE SET.-2025 A SET.-2025", (date(2025, 9, 1), date(2025, 9, 30))),
        ("DE SEP.-2025 A DIC.-2025", (date(2025, 9, 1), date(2025, 12, 31))),
        ("de feb.-2024 a feb.-2024", (date(2024, 2, 1), date(2024, 2, 29))),
    ],
)
def test_period_covers_whole_months(period: str, expected: tuple[date, date]) -> None:
    rows = [["Período: " + period], ["Registros: 10"], ["Partida Aduanera"]]

    header = read_header(rows)

    assert (header.period_from, header.period_to) == expected


@pytest.mark.parametrize(
    ("rows", "message"),
    [
        ([["Registros: 10"], ["Partida Aduanera"]], "«Período:»"),
        ([["Período: DE ENE.-2023 A NOV.-2026"], ["Partida Aduanera"]], "Registros"),
        ([["Período: DE ENE.-2023 A NOV.-2026"], ["Registros: 10"]], "Partida"),
        (
            [["Período: DE XYZ.-2023 A NOV.-2026"], ["Registros: 10"]],
            "periodo",
        ),
        ([["Período: DE ENE.-2023 A NOV.-2026"], ["Registros: diez"]], "registros"),
    ],
)
def test_a_file_without_the_veritrade_header_is_rejected(
    rows: list[list[str | None]], message: str
) -> None:
    with pytest.raises(NotAVeritradeFile, match=message):
        read_header(rows)


# ── Tipado ────────────────────────────────────────────────────────────────


def errors_of(rows: pl.DataFrame) -> list[list[dict[str, Any]]]:
    return list(rows["errors"].to_list())


def test_types_a_valid_row_without_errors() -> None:
    rows = type_rows(sheet(VALID_TEXT), columns_row=5)

    row = rows.row(0, named=True)
    assert row["tariff_code"] == "9617001000"
    assert row["declared_on"] == date(2026, 1, 9)
    assert row["importer_name"] == "ANDES HOGAR S.A.C."
    assert row["fob_usd"] == Decimal("106.43")
    assert row["quantity_1"] == Decimal("12")
    assert row["excel_row"] == 7
    assert row["errors"] == []


def test_amounts_are_exact_decimals() -> None:
    rows = type_rows(sheet(VALID_TEXT | {"U$ FOB Tot": "0.1"}), columns_row=5)

    assert rows["fob_usd"].dtype == pl.Decimal(20, 6)
    assert rows["fob_usd"][0] == Decimal("0.1")


def test_accepts_dates_written_by_hand() -> None:
    rows = type_rows(sheet(VALID_TEXT | {"Fecha": "09/01/2026"}), columns_row=5)

    assert rows["declared_on"][0] == date(2026, 1, 9)
    assert errors_of(rows) == [[]]


@pytest.mark.parametrize(
    ("header", "value", "message", "read"),
    [
        ("Fecha", "31/02/2026", "no es una fecha", "31/02/2026"),
        ("U$ FOB Tot", "ciento seis", "no es un número", "ciento seis"),
        ("U$ CIF Tot", "1,234.50", "no es un número", "1,234.50"),
        (
            "Partida Aduanera",
            "3926.90.90",
            "no es una partida de 10 dígitos",
            "3926.90.90",
        ),
        ("Descripcion Comercial", "   ", "falta", None),
        ("U$ FOB Tot", None, "falta", None),
        ("Qty 1", None, "falta", None),
        ("Kg Bruto", " catorce ", "no es un número", "catorce"),
        ("ETA", "mañana", "no es una fecha", "mañana"),
    ],
)
def test_a_bad_cell_keeps_the_row_with_its_error_and_the_value_read(
    header: str, value: str | None, message: str, read: str | None
) -> None:
    rows = type_rows(sheet(VALID_TEXT, VALID_TEXT | {header: value}), columns_row=5)

    assert rows.height == 2
    assert errors_of(rows) == [
        [],
        [{"column": header, "message": message, "value": read}],
    ]
    assert rows["excel_row"].to_list() == [7, 8]


def test_removes_nul_characters_that_postgres_rejects() -> None:
    rows = type_rows(
        sheet(VALID_TEXT | {"Naviera": "MAERSK\x00 LINE\x00", "Canal": "\x00"}),
        columns_row=5,
    )

    assert rows["shipping_line"][0] == "MAERSK LINE"
    assert rows["customs_channel"][0] is None


def test_not_available_is_an_empty_cell() -> None:
    rows = type_rows(
        sheet(
            VALID_TEXT
            | {
                "Importador": "N/A        ",
                "Embarcador / Exportador": "n/a",
                "Cod. Tributario": " N/A",
            }
        ),
        columns_row=5,
    )

    row = rows.row(0, named=True)
    assert row["importer_name"] is None
    assert row["supplier_name"] is None
    assert row["importer_tax_id"] is None
    assert row["errors"] == []


def test_optional_empty_cells_are_not_errors() -> None:
    rows = type_rows(sheet(VALID_TEXT | {"Kg Bruto": None}), columns_row=5)

    assert rows["gross_weight_kg"][0] is None
    assert errors_of(rows) == [[]]


def test_required_descriptions_may_be_empty() -> None:
    empty = dict.fromkeys(DESCRIPTIONS_ALLOWED_EMPTY, " \x00 ")

    rows = type_rows(sheet(VALID_TEXT | empty), columns_row=5)

    assert errors_of(rows) == [[]]


def test_a_file_with_only_the_required_columns_is_read() -> None:
    headers = [column.header for column in COLUMNS if column.required]

    rows = type_rows(sheet(VALID_TEXT, headers=headers), columns_row=5)

    row = rows.row(0, named=True)
    assert row["fob_usd"] == Decimal("106.43")
    assert row["declared_on"] is None
    assert row["cif_usd"] is None
    assert row["errors"] == []


def test_a_row_can_have_several_errors() -> None:
    bad = VALID_TEXT | {"Fecha": "x", "U$ FOB Tot": "y"}

    rows = type_rows(sheet(bad), columns_row=5)

    assert {error["column"] for error in errors_of(rows)[0]} == {"Fecha", "U$ FOB Tot"}


def test_a_missing_optional_column_becomes_empty() -> None:
    headers = [h for h in HEADERS if h != "Naviera"]

    rows = type_rows(sheet(VALID_TEXT, headers=headers), columns_row=5)

    assert rows["shipping_line"][0] is None
    assert rows.columns[: len(COLUMNS) + 1] == ["excel_row"] + [
        column.name for column in COLUMNS
    ]


def test_the_required_columns_are_price_and_descriptions() -> None:
    required = {column.header for column in COLUMNS if column.required}

    assert required == {
        "Partida Aduanera",
        "Qty 1",
        "U$ FOB Tot",
        "Descripcion Comercial",
        *DESCRIPTIONS_ALLOWED_EMPTY,
    }


def test_a_missing_required_column_rejects_the_file() -> None:
    headers = [h for h in HEADERS if h not in ("U$ FOB Tot", "Descripcion3")]

    with pytest.raises(
        NotAVeritradeFile,
        match="U\\$ FOB Tot, Descripcion3. Expórtalo de nuevo desde Veritrade"
        " incluyendo esas columnas",
    ):
        type_rows(sheet(VALID_TEXT, headers=headers), columns_row=5)


# ── Archivo completo ──────────────────────────────────────────────────────


def test_reads_an_invented_file_with_the_real_structure(tmp_path: Path) -> None:
    path = write_veritrade(
        tmp_path / "veritrade.xlsx",
        [
            VALID_ROW,
            dict(VALID_ROW) | {"Fecha": "fecha rota"},
            dict(VALID_ROW) | {"U$ FOB Tot": "monto roto"},
        ],
        declared="3",
    )

    result = read_veritrade(path)

    summary = result.summary()
    assert summary.period_from == date(2023, 1, 1)
    assert summary.period_to == date(2026, 11, 30)
    assert (summary.declared_rows, summary.rows_read) == (3, 3)
    assert summary.rows_with_errors == 2
    assert result.rows["excel_row"].to_list() == [7, 8, 9]
    assert result.rows["fob_usd"][0] == Decimal("106.43")
    assert result.rows["declared_on"][0] == date(2026, 1, 9)
    assert errors_of(result.rows) == [
        [],
        [{"column": "Fecha", "message": "no es una fecha", "value": "fecha rota"}],
        [{"column": "U$ FOB Tot", "message": "no es un número", "value": "monto roto"}],
    ]


def test_keeps_the_difference_between_declared_and_read(tmp_path: Path) -> None:
    path = write_veritrade(
        tmp_path / "veritrade.xlsx", [VALID_ROW, VALID_ROW], declared="1.250"
    )

    summary = read_veritrade(path).summary()

    assert (summary.declared_rows, summary.rows_read) == (1250, 2)
