"""Completa las filas leídas del Excel antes de cargarlas.

Funciones puras sobre el DataFrame de veritrade.type_rows:
- atributos (capacidad, material, marca) y clasificación de la descripción,
  con el grupo de las que ninguna regla reconoce;
- mes del periodo y costo puesto unitario;
- precio atípico dentro de cada familia y unidad.

Las divisiones se hacen con Decimal en Python: Polars falla con una división
por cero en Decimal, y así el redondeo queda explícito (HALF_UP, 6 decimales).
"""

from collections.abc import Sequence
from decimal import ROUND_HALF_UP, Decimal
from statistics import median

import polars as pl

from qhahua_etl.catalog.classification import (
    Classification,
    Classifier,
    ReviewReason,
    memory_key,
    out_of_market_keys,
)
from qhahua_etl.catalog.extraction import AttributeExtractor, ExtractedAttributes
from qhahua_etl.catalog.grouping import Group, group_descriptions
from qhahua_etl.catalog.models import Catalog
from qhahua_etl.ingestion.veritrade import DECIMAL_TYPE

DESCRIPTION = "commercial_description"
BATCH = "import_batch_id"
POSITION = "_position"
DECIMAL_PLACES = Decimal("0.000001")

# Derechos que forman el costo puesto. El IGV y el IPM no entran: la empresa
# los recupera como crédito fiscal. Comprobado contra la columna
# "U$ (CIF + Imp) Und 1" de un Excel real (3.750 de 3.750 filas).
DUTY_COLUMNS = (
    "ad_valorem_usd",
    "isc_usd",
    "specific_duties_usd",
    "surcharge_usd",
    "antidumping_usd",
)

# Precio atípico: el FOB unitario está más de OUTLIER_FACTOR veces por encima o
# por debajo de la mediana de su familia y unidad en el lote. Con menos de
# OUTLIER_MIN_GROUP filas la mediana no es confiable y no se marca nada.
OUTLIER_FACTOR = Decimal(3)
OUTLIER_MIN_GROUP = 5

DESCRIBED_SCHEMA = pl.Schema(
    {
        DESCRIPTION: pl.String(),
        "capacity_ml": pl.Decimal(12, 0),
        "material_id": pl.Int64(),
        "brand_id": pl.Int64(),
        "ambiguous_attributes": pl.List(pl.String()),
        "product_family_id": pl.Int64(),
        "classification_confidence": pl.Float64(),
        "classification_method": pl.String(),
        "review_reason": pl.String(),
        "candidate_family_ids": pl.List(pl.Int64()),
        "description_group": pl.String(),
        "out_of_market": pl.Boolean(),
    }
)

type DescribedRow = tuple[object, ...]


def enrich(rows: pl.DataFrame, catalog: Catalog) -> pl.DataFrame:
    described = describe(rows, catalog)
    return described.with_columns(
        pl.col("declared_on").dt.truncate("1mo").alias("period_month"),
        pl.Series("landed_unit_usd", landed_unit_costs(described), dtype=DECIMAL_TYPE),
        pl.Series("is_outlier", outliers(described), dtype=pl.Boolean),
    )


def reclassify(rows: pl.DataFrame, catalog: Catalog) -> pl.DataFrame:
    """Vuelve a clasificar filas ya cargadas, sin releer su Excel.

    El precio atípico se recalcula dentro de cada lote, como al cargarlo.
    """
    described = describe(rows, catalog).with_row_index(POSITION)
    flags = [False] * described.height
    for batch in described.partition_by(BATCH):
        for position, flag in zip(batch[POSITION], outliers(batch), strict=True):
            flags[position] = flag
    return described.drop(POSITION).with_columns(
        pl.Series("is_outlier", flags, dtype=pl.Boolean)
    )


def describe(rows: pl.DataFrame, catalog: Catalog) -> pl.DataFrame:
    """Agrega atributos y clasificación según la descripción comercial.

    Cada descripción distinta se procesa una vez: en un lote se repiten mucho.
    Las que ninguna regla clasifica se agrupan con las parecidas. La marca
    fuera de mercado sale de la memoria de la revisión.
    """
    classifier = Classifier.for_catalog(catalog)
    extractor = AttributeExtractor(catalog)
    key = pl.col(DESCRIPTION).fill_null("")
    descriptions = rows.select(key).unique().to_series().sort().to_list()
    classifications = {text: classifier.classify(text) for text in descriptions}
    out_of_market = out_of_market_keys(catalog.decisions)
    groups = group_descriptions(
        [
            text
            for text, classification in classifications.items()
            if classification.review_reason is ReviewReason.UNCLASSIFIED
        ],
        catalog,
    )
    described = pl.DataFrame(
        [
            _describe_one(
                text,
                classifications[text],
                extractor.extract(text),
                groups.get(text),
                out_of_market=memory_key(text) in out_of_market,
            )
            for text in descriptions
        ],
        schema=DESCRIBED_SCHEMA,
        orient="row",
    )
    return (
        rows.with_columns(key.alias("_key"))
        .join(
            described.rename({DESCRIPTION: "_key"}),
            on="_key",
            how="left",
            maintain_order="left",
        )
        .drop("_key")
    )


def _describe_one(
    text: str,
    classification: Classification,
    attributes: ExtractedAttributes,
    group: Group | None,
    *,
    out_of_market: bool,
) -> DescribedRow:
    if group is not None:
        classification = group.classification()
    return (
        text,
        attributes.capacity_ml,
        attributes.material_id,
        attributes.brand_id,
        sorted(attributes.ambiguous),
        classification.product_family_id,
        classification.confidence,
        classification.method,
        classification.review_reason,
        sorted(classification.candidate_family_ids),
        group.label if group is not None else None,
        out_of_market,
    )


def landed_unit_costs(rows: pl.DataFrame) -> list[Decimal | None]:
    """(CIF + derechos) / Qty 1; vacío sin CIF o sin cantidad."""
    duties = pl.sum_horizontal(pl.col(column) for column in DUTY_COLUMNS)
    totals = rows.select(
        (pl.col("cif_usd") + duties.fill_null(0)).alias("total"), "quantity_1"
    )
    return [_divide(total, quantity) for total, quantity in totals.iter_rows()]


def outliers(rows: pl.DataFrame) -> list[bool]:
    flags = [False] * rows.height
    prices = rows.select(
        pl.int_range(pl.len()).alias("index"),
        "product_family_id",
        "unit_1",
        "fob_usd",
        "quantity_1",
    ).drop_nulls()
    for group in prices.partition_by("product_family_id", "unit_1"):
        unit_prices = [
            _divide(fob, quantity)
            for fob, quantity in group.select("fob_usd", "quantity_1").iter_rows()
        ]
        for index in _outlier_positions(unit_prices):
            flags[group["index"][index]] = True
    return flags


def _outlier_positions(unit_prices: Sequence[Decimal | None]) -> list[int]:
    known = [price for price in unit_prices if price is not None]
    if len(known) < OUTLIER_MIN_GROUP:
        return []
    middle = median(known)
    if middle == 0:
        return []
    return [
        position
        for position, price in enumerate(unit_prices)
        if price is not None
        and (price > middle * OUTLIER_FACTOR or price < middle / OUTLIER_FACTOR)
    ]


def _divide(numerator: Decimal | None, denominator: Decimal | None) -> Decimal | None:
    if numerator is None or not denominator:
        return None
    return (numerator / denominator).quantize(DECIMAL_PLACES, ROUND_HALF_UP)
