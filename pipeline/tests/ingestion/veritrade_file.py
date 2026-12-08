"""Genera Excel inventados con la estructura de Veritrade para los tests.

Ningún dato es real: empresas, productos y montos son de ejemplo.
"""

from collections.abc import Mapping, Sequence
from datetime import datetime
from pathlib import Path

import polars as pl
import xlsxwriter

from qhahua_etl.ingestion.veritrade import COLUMNS

type CellValue = str | int | float | datetime | None

HEADERS = [column.header for column in COLUMNS]

VALID_ROW: Mapping[str, CellValue] = {
    "Partida Aduanera": "9617001000",
    "Descripcion de la Partida Aduanera": "TERMOS Y DEMAS RECIPIENTES ISOTERMICOS",
    "Aduana": "MARITIMA DEL CALLAO",
    "Fecha": datetime(2026, 1, 9),
    "ETA": datetime(2026, 1, 17),
    "Importador": "ANDES HOGAR S.A.C.   ",
    "Embarcador / Exportador": "NINGBO EJEMPLO CO LTD",
    "Kg Bruto": 14.14,
    "Qty 1": 12,
    "Und 1": "U",
    "U$ FOB Tot": 106.43,
    "U$ Flete Tot": 3.39,
    "U$ Seguro Tot": 0.19,
    "U$ CIF Tot": 110.01,
    "Pais de Origen": "CHINA",
    "Descripcion Comercial": "TERMO DE ACERO 500 ML, EJEMPLO, S/M",
}


def write_veritrade(
    path: Path,
    rows: Sequence[Mapping[str, CellValue]],
    *,
    declared: str | None = None,
    period: str = "DE ENE.-2023 A NOV.-2026",
    headers: Sequence[str] = HEADERS,
) -> Path:
    """Escribe el Excel; declared por defecto = cantidad de filas, como "3.750"."""
    declared = f"{len(rows):,}".replace(",", ".") if declared is None else declared
    workbook = xlsxwriter.Workbook(path)
    sheet = workbook.add_worksheet("Veritrade")
    date_format = workbook.add_format({"num_format": "dd/mm/yyyy"})

    sheet.write(0, 0, "PERU - IMPORTACIONES")
    sheet.write(1, 0, "[Importador] ANDES HOGAR S.A.C.")
    sheet.write(2, 0, f"Período: {period}")
    sheet.write(3, 0, f"Registros: {declared}")
    sheet.write_row(5, 0, headers)
    for offset, row in enumerate(rows):
        for column, header in enumerate(headers):
            value = row.get(header)
            if isinstance(value, datetime):
                sheet.write_datetime(6 + offset, column, value, date_format)
            elif value is not None:
                sheet.write(6 + offset, column, value)
    workbook.close()
    return path


def sheet(
    *rows: Mapping[str, str | None], headers: list[str] = HEADERS
) -> pl.DataFrame:
    """La hoja como la entrega fastexcel con dtypes="string"."""
    data = {header: [row.get(header) for row in rows] for header in headers}
    return pl.DataFrame(data, schema=dict.fromkeys(headers, pl.String))


VALID_TEXT: dict[str, str | None] = {
    "Partida Aduanera": "9617001000",
    "Fecha": "2026-01-09 00:00:00",
    "Importador": " ANDES HOGAR S.A.C. ",
    "Qty 1": "12",
    "Und 1": "U",
    "U$ FOB Tot": "106.43",
    "U$ CIF Tot": "110.01",
    "Descripcion Comercial": "TERMO DE ACERO 500 ML",
}
