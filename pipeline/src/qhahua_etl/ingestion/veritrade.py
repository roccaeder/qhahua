"""Lector del Excel de importaciones de Veritrade.

El archivo trae una cabecera y luego la tabla:

    PERU - IMPORTACIONES
    [Importador] …
    Período: DE ENE.-2023 A NOV.-2026
    Registros: 3.750
    (fila vacía)
    Partida Aduanera | Descripcion de la Partida Aduanera | Aduana | …
    3926909090       | …

Tres etapas, cada una probable por separado: leer la cabecera, leer la hoja
(todo como texto, para que los montos no pasen por float) y tipar cada fila.
Ninguna fila se descarta: las que no se pueden tipar llevan sus errores.
"""

import calendar
import re
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import date
from enum import StrEnum
from pathlib import Path

import fastexcel
import polars as pl

from qhahua_etl.shared.errors import PermanentError


class NotAVeritradeFile(PermanentError):
    pass


# ── Cabecera ──────────────────────────────────────────────────────────────

# La tabla empieza en la fila 6 en los archivos conocidos; se busca en las
# primeras filas por si Veritrade agrega una línea a la cabecera.
HEADER_SEARCH_ROWS = 20
FIRST_COLUMN = "Partida Aduanera"
PERIOD_LABEL = "Período:"
DECLARED_LABEL = "Registros:"

MONTHS = {
    "ENE": 1,
    "FEB": 2,
    "MAR": 3,
    "ABR": 4,
    "MAY": 5,
    "JUN": 6,
    "JUL": 7,
    "AGO": 8,
    "SET": 9,
    "SEP": 9,
    "OCT": 10,
    "NOV": 11,
    "DIC": 12,
}
# "DE ENE.-2023 A NOV.-2026"
PERIOD_PATTERN = re.compile(
    r"DE\s+(?P<from_month>[A-Z]{3})\.?-(?P<from_year>\d{4})\s+"
    r"A\s+(?P<to_month>[A-Z]{3})\.?-(?P<to_year>\d{4})"
)

type Cell = str | None


@dataclass(frozen=True, slots=True)
class Header:
    period_from: date
    # Último día del mes final: el periodo lo incluye completo.
    period_to: date
    declared_rows: int
    # Índice (desde 0) de la fila con los nombres de columna.
    columns_row: int


def read_header(top_rows: Sequence[Sequence[Cell]]) -> Header:
    """Periodo, registros declarados y dónde empieza la tabla."""
    period = _labeled_value(top_rows, PERIOD_LABEL)
    declared = _labeled_value(top_rows, DECLARED_LABEL)
    period_from, period_to = _parse_period(period)
    return Header(
        period_from=period_from,
        period_to=period_to,
        declared_rows=_parse_declared(declared),
        columns_row=_columns_row(top_rows),
    )


def _labeled_value(rows: Sequence[Sequence[Cell]], label: str) -> str:
    for row in rows:
        first = _first_cell(row)
        if first.startswith(label):
            return first.removeprefix(label).strip()
    raise NotAVeritradeFile(
        f"No es un Excel de Veritrade: no se encontró «{label}» en la cabecera"
    )


def _columns_row(rows: Sequence[Sequence[Cell]]) -> int:
    for index, row in enumerate(rows):
        if _first_cell(row) == FIRST_COLUMN:
            return index
    raise NotAVeritradeFile(
        f"No es un Excel de Veritrade: no se encontró la columna «{FIRST_COLUMN}»"
    )


def _first_cell(row: Sequence[Cell]) -> str:
    return next((cell.strip() for cell in row if cell and cell.strip()), "")


def _parse_period(text: str) -> tuple[date, date]:
    match = PERIOD_PATTERN.search(text.upper())
    if (
        match is None
        or match["from_month"] not in MONTHS
        or match["to_month"] not in MONTHS
    ):
        raise NotAVeritradeFile(f"No se entiende el periodo de la cabecera: «{text}»")
    start_year, start_month = int(match["from_year"]), MONTHS[match["from_month"]]
    end_year, end_month = int(match["to_year"]), MONTHS[match["to_month"]]
    last_day = calendar.monthrange(end_year, end_month)[1]
    return date(start_year, start_month, 1), date(end_year, end_month, last_day)


def _parse_declared(text: str) -> int:
    # "3.750": el punto separa los miles.
    digits = text.replace(".", "").replace(",", "")
    if not digits.isdigit():
        raise NotAVeritradeFile(
            f"No se entiende el número de registros de la cabecera: «{text}»"
        )
    return int(digits)


# ── Columnas ──────────────────────────────────────────────────────────────


class Kind(StrEnum):
    TEXT = "text"
    DECIMAL = "decimal"
    DATE = "date"
    TARIFF_CODE = "tariff_code"


@dataclass(frozen=True, slots=True)
class Column:
    header: str  # Como viene en el Excel.
    name: str  # Como se llama aquí y en la base.
    kind: Kind = Kind.TEXT
    # Sin la columna, el archivo se rechaza.
    required: bool = False
    # Una celda vacía de una columna obligatoria no es error: las descripciones
    # secundarias se exigen porque de ellas sale la categoría, pero muchas
    # filas las traen vacías.
    allow_empty: bool = False


# Obligatorias: lo que hace falta para el precio (partida, cantidad y FOB) y
# para clasificar (las descripciones). Las demás se guardan si vienen.
# Las 8 columnas de precio unitario (U$ FOB Und 1 … U$ (CIF + Imp) Und 2) no
# se leen: se calculan de los totales y las cantidades.
COLUMNS: tuple[Column, ...] = (
    Column("Partida Aduanera", "tariff_code", Kind.TARIFF_CODE, required=True),
    Column(
        "Descripcion de la Partida Aduanera",
        "tariff_description",
        required=True,
        allow_empty=True,
    ),
    Column("Aduana", "customs_office"),
    Column("DUA / DAM", "declaration_number"),
    Column("Fecha", "declared_on", Kind.DATE),
    Column("ETA", "arrives_on", Kind.DATE),
    Column("Manifiesto Nr.", "manifest_number"),
    Column("Cod. Tributario", "importer_tax_id"),
    Column("Importador", "importer_name"),
    Column("Embarcador / Exportador", "supplier_name"),
    Column("Kg Bruto", "gross_weight_kg", Kind.DECIMAL),
    Column("Kg Neto", "net_weight_kg", Kind.DECIMAL),
    Column("Qty 1", "quantity_1", Kind.DECIMAL, required=True),
    Column("Und 1", "unit_1"),
    Column("Qty 2", "quantity_2", Kind.DECIMAL),
    Column("Und 2", "unit_2"),
    Column("U$ FOB Tot", "fob_usd", Kind.DECIMAL, required=True),
    Column("U$ Flete Tot", "freight_usd", Kind.DECIMAL),
    Column("U$ CFR Tot", "cfr_usd", Kind.DECIMAL),
    Column("U$ Seguro Tot", "insurance_usd", Kind.DECIMAL),
    Column("U$ CIF Tot", "cif_usd", Kind.DECIMAL),
    Column("Pais de Origen", "origin_country"),
    Column("Pais de Compra", "purchase_country"),
    Column("Puerto de Embarque", "loading_port"),
    Column("Via", "transport_mode"),
    Column("Agencia de transporte", "carrier_agency"),
    Column("Agente de Aduana", "customs_agent"),
    Column("Banco", "bank"),
    Column("Almacen", "warehouse"),
    Column("Estado", "goods_condition"),
    Column("Descripcion Comercial", "commercial_description", required=True),
    Column("Ad Valorem", "ad_valorem_usd", Kind.DECIMAL),
    Column("IGV", "igv_usd", Kind.DECIMAL),
    Column("ISC", "isc_usd", Kind.DECIMAL),
    Column("IPM", "ipm_usd", Kind.DECIMAL),
    Column("Derechos Espec.", "specific_duties_usd", Kind.DECIMAL),
    Column("Sobretasa", "surcharge_usd", Kind.DECIMAL),
    Column("AntiDumping", "antidumping_usd", Kind.DECIMAL),
    Column("Fecha Embarque", "shipped_on", Kind.DATE),
    Column("Descripcion1", "description_1"),
    Column("Descripcion2", "description_2", required=True, allow_empty=True),
    Column("Descripcion3", "description_3", required=True, allow_empty=True),
    Column("Descripcion4", "description_4", required=True, allow_empty=True),
    Column("Descripcion5", "description_5", required=True, allow_empty=True),
    Column("Naviera", "shipping_line"),
    Column("Agente Carga(Origen)", "origin_freight_agent"),
    Column("Agente Carga(Destino)", "destination_freight_agent"),
    Column("Canal", "customs_channel"),
)

# Hasta 14 enteros y 6 decimales: los montos de Veritrade traen 2 y las
# cantidades hasta 3, así que no se redondea nada.
DECIMAL_TYPE = pl.Decimal(precision=20, scale=6)
# Una celda de fecha de Excel llega como "2026-01-09 00:00:00"; una escrita a
# mano, como "09/01/2026".
DATE_FORMATS = ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d", "%d/%m/%Y")
TARIFF_CODE_PATTERN = r"^\d{10}$"

MISSING = "falta"
INVALID = {
    Kind.DECIMAL: "no es un número",
    Kind.DATE: "no es una fecha",
    Kind.TARIFF_CODE: "no es una partida de 10 dígitos",
}

NUL = "\x00"
# Veritrade escribe "N/A" cuando no tiene el dato (importador, embarcador,
# RUC): es una celda vacía, no un nombre.
NOT_AVAILABLE = "N/A"

ERRORS = "errors"
EXCEL_ROW = "excel_row"


# ── Hoja y tipado ─────────────────────────────────────────────────────────


@dataclass(frozen=True, slots=True)
class ReadSummary:
    """Lo que se guarda en el lote."""

    period_from: date
    period_to: date
    declared_rows: int
    rows_read: int
    rows_with_errors: int


@dataclass(frozen=True, slots=True)
class ReadResult:
    header: Header
    # Una fila por fila del Excel: las columnas de COLUMNS ya tipadas, más
    # excel_row (número de fila en el Excel) y errors (lista de
    # {column, message, value}; vacía si la fila está bien).
    rows: pl.DataFrame

    def summary(self) -> ReadSummary:
        return ReadSummary(
            period_from=self.header.period_from,
            period_to=self.header.period_to,
            declared_rows=self.header.declared_rows,
            rows_read=self.rows.height,
            rows_with_errors=self.rows.filter(pl.col(ERRORS).list.len() > 0).height,
        )


def read_veritrade(path: Path) -> ReadResult:
    header = read_veritrade_header(path)
    return ReadResult(header, read_veritrade_rows(path, header))


def read_veritrade_header(path: Path) -> Header:
    top_rows = (
        fastexcel.read_excel(path)
        .load_sheet(0, header_row=None, n_rows=HEADER_SEARCH_ROWS, dtypes="string")
        .to_polars()
        .rows()
    )
    return read_header(top_rows)


def read_veritrade_rows(path: Path, header: Header) -> pl.DataFrame:
    sheet = fastexcel.read_excel(path).load_sheet(
        0, header_row=header.columns_row, dtypes="string"
    )
    return type_rows(sheet.to_polars(), header.columns_row)


def type_rows(raw: pl.DataFrame, columns_row: int) -> pl.DataFrame:
    """Convierte la hoja leída como texto a columnas tipadas, con errores."""
    missing = [c.header for c in COLUMNS if c.required and c.header not in raw.columns]
    if missing:
        raise NotAVeritradeFile(
            f"Al archivo le faltan las columnas {', '.join(missing)}. Expórtalo de"
            " nuevo desde Veritrade incluyendo esas columnas."
        )

    text = raw.select(_clean_text(column, raw.columns) for column in COLUMNS)
    # En un mismo with_columns todas las expresiones leen el texto original:
    # los errores comparan el texto con su conversión.
    checks = [_error(column) for column in COLUMNS if _can_fail(column)]
    return text.with_columns(
        *(_convert(column).alias(column.name) for column in COLUMNS),
        pl.concat_list(checks).list.drop_nulls().alias(ERRORS),
    ).with_row_index(EXCEL_ROW, offset=_first_data_row(columns_row))


def _first_data_row(columns_row: int) -> int:
    # columns_row cuenta desde 0; el Excel numera desde 1 y los datos empiezan
    # en la fila siguiente a los nombres de columna.
    return columns_row + 2


def _clean_text(column: Column, available: list[str]) -> pl.Expr:
    if column.header not in available:
        return pl.lit(None, dtype=pl.String).alias(column.name)
    # Veritrade deja caracteres NUL en algunos textos (Naviera, Descripcion5…)
    # y PostgreSQL no los acepta.
    stripped = (
        pl.col(column.header).str.replace_all(NUL, "", literal=True).str.strip_chars()
    )
    empty = (stripped == "") | (stripped.str.to_uppercase() == NOT_AVAILABLE)
    return pl.when(empty).then(None).otherwise(stripped).alias(column.name)


def _convert(column: Column) -> pl.Expr:
    value = pl.col(column.name)
    match column.kind:
        case Kind.TEXT:
            return value
        case Kind.DECIMAL:
            return value.cast(DECIMAL_TYPE, strict=False)
        case Kind.DATE:
            return pl.coalesce(
                value.str.to_date(date_format, strict=False)
                for date_format in DATE_FORMATS
            )
        case Kind.TARIFF_CODE:
            return pl.when(value.str.contains(TARIFF_CODE_PATTERN)).then(value)


def _must_have_value(column: Column) -> bool:
    return column.required and not column.allow_empty


def _can_fail(column: Column) -> bool:
    return _must_have_value(column) or column.kind != Kind.TEXT


def _error(column: Column) -> pl.Expr:
    """{column, message, value} si la celda tiene un problema; nulo si está bien.

    value es el texto que se leyó de la celda (nulo si estaba vacía): con él se
    sabe qué corregir en el Excel.
    """
    value = pl.col(column.name)
    if_empty = MISSING if _must_have_value(column) else None
    problem = (
        pl.when(value.is_null())
        .then(pl.lit(if_empty, dtype=pl.String))
        .when(_convert(column).is_null())
        .then(pl.lit(INVALID.get(column.kind), dtype=pl.String))
    )
    return pl.when(problem.is_not_null()).then(
        pl.struct(
            pl.lit(column.header).alias("column"),
            problem.alias("message"),
            value.alias("value"),
        )
    )
