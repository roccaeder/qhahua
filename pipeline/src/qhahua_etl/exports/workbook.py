"""Arma el Excel de la lista de registros: encabezados en español, montos como
números con 2 decimales y una fila por importación, en el orden de la pantalla.
"""

from pathlib import Path

import polars as pl

SHEET = "Registros"
MONEY_FORMAT = "#,##0.00"
QUANTITY_FORMAT = "#,##0.###"
DATE_FORMAT = "dd/mm/yyyy"

# Columna de la consulta → encabezado del Excel.
HEADERS = {
    "declared_on": "Fecha",
    "commercial_description": "Descripción comercial",
    "segment": "Segmento",
    "category": "Categoría",
    "subcategory": "Subcategoría",
    "classification_method": "Método de clasificación",
    "out_of_market": "Fuera de mercado",
    "supplier_name": "Proveedor",
    "origin_country": "País de origen",
    "tariff_code": "Partida",
    "quantity_1": "Cantidad",
    "unit_1": "Unidad",
    "fob_usd": "FOB (US$)",
    "cif_usd": "CIF (US$)",
}
METHODS = {
    "rule": "Regla",
    "similarity": "Similitud",
    "group": "Grupo",
    "manual": "Revisión",
}
YES, NO = "Sí", "No"


def write_workbook(rows: pl.DataFrame, path: Path) -> None:
    readable = rows.with_columns(
        pl.col("classification_method").replace_strict(
            METHODS, default=None, return_dtype=pl.String()
        ),
        pl.when(pl.col("out_of_market"))
        .then(pl.lit(YES))
        .otherwise(pl.lit(NO))
        .alias("out_of_market"),
    ).rename(HEADERS)
    readable.write_excel(
        path,
        worksheet=SHEET,
        column_formats={
            HEADERS["fob_usd"]: MONEY_FORMAT,
            HEADERS["cif_usd"]: MONEY_FORMAT,
            HEADERS["quantity_1"]: QUANTITY_FORMAT,
        },
        dtype_formats={pl.Date: DATE_FORMAT},
        autofit=True,
        include_header=True,
    )
