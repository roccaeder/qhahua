from decimal import Decimal

from qhahua_etl.catalog import (
    Attribute,
    AttributeExtractor,
    Brand,
    Catalog,
    ExtractedAttributes,
    Material,
)

STEEL = Material(id=1, name="Acero")
STAINLESS_STEEL = Material(id=2, name="Acero inoxidable")
CERAMIC = Material(id=3, name="Cerámica")
GLASS = Material(id=4, name="Vidrio")
# Marcas inventadas: el repositorio es público.
ANDINA = Brand(id=10, name="Andina")
KALLPA = Brand(id=11, name="KALLPA")

EXTRACTOR = AttributeExtractor(
    Catalog(
        rules=(),
        materials=(STEEL, STAINLESS_STEEL, CERAMIC, GLASS),
        brands=(ANDINA, KALLPA),
    )
)


def test_reads_capacity_material_and_brand() -> None:
    assert EXTRACTOR.extract(
        "TERMO ACERO INOXIDABLE 24OZ ANDINA COLOR NEGRO"
    ) == ExtractedAttributes(
        capacity_ml=Decimal(710),
        material_id=STAINLESS_STEEL.id,
        brand_id=ANDINA.id,
        ambiguous=frozenset(),
    )


def test_ignores_case_accents_and_garbage_characters() -> None:
    result = EXTRACTOR.extract("TAZA\x00CERAMICA  kallpa\t350CC")

    assert result.material_id == CERAMIC.id
    assert result.brand_id == KALLPA.id
    assert result.capacity_ml == Decimal(350)


def test_longer_name_wins_over_the_one_inside_it() -> None:
    assert EXTRACTOR.extract("VASO ACERO INOXIDABLE").material_id == STAINLESS_STEEL.id
    assert EXTRACTOR.extract("VASO ACERO PINTADO").material_id == STEEL.id


def test_names_match_whole_words_only() -> None:
    assert EXTRACTOR.extract("BOTELLA VIDRIOSA ANDINAS").material_id is None
    assert EXTRACTOR.extract("BOTELLA VIDRIOSA ANDINAS").brand_id is None


def test_missing_values_stay_empty_and_are_not_doubtful() -> None:
    assert EXTRACTOR.extract("ARTICULO DE COCINA") == ExtractedAttributes(
        capacity_ml=None, material_id=None, brand_id=None, ambiguous=frozenset()
    )


def test_several_distinct_values_are_doubtful_and_left_empty() -> None:
    result = EXTRACTOR.extract("SET TERMO ACERO 500ML Y TAZA CERAMICA 350ML ANDINA")

    assert result.capacity_ml is None
    assert result.material_id is None
    assert result.brand_id == ANDINA.id
    assert result.ambiguous == {Attribute.CAPACITY, Attribute.MATERIAL}


def test_empty_catalog_still_reads_capacity() -> None:
    extractor = AttributeExtractor(Catalog(rules=(), materials=(), brands=()))

    assert extractor.extract("TERMO 1.9 LT ACERO") == ExtractedAttributes(
        capacity_ml=Decimal(1900),
        material_id=None,
        brand_id=None,
        ambiguous=frozenset(),
    )
