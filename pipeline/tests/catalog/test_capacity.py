from decimal import Decimal

import pytest

from qhahua_etl.catalog.capacity import find_capacities


@pytest.mark.parametrize(
    ("text", "milliliters"),
    [
        ("termo acero 24oz", "710"),
        ("botella 1.9 lt azul", "1900"),
        ("vaso 500ml", "500"),
        ("vaso 500 ml", "500"),
        ("taza 350 cc", "350"),
        ("termo 1,5 l", "1500"),
        ("termo 2 litros", "2000"),
        ("botella 1 litro", "1000"),
        ("jarra 1.2lts", "1200"),
        ("vaso 20 fl oz", "591"),
        ("vaso 20 fl. oz", "591"),
        ("set 6x500ml", "500"),
        ("envase con tapa, capacidad 2.2 l", "2200"),
        ("caja de plastico 30 lts", "30000"),
    ],
)
def test_reads_capacity_in_milliliters(text: str, milliliters: str) -> None:
    assert find_capacities(text) == {Decimal(milliliters)}


@pytest.mark.parametrize(
    "text",
    [
        "termo acero inoxidable",
        "caja de 12lbs",
        "modelo l500 color negro",
        "termolux 3000",
    ],
)
def test_finds_nothing_without_a_number_and_its_unit(text: str) -> None:
    assert find_capacities(text) == frozenset()


@pytest.mark.parametrize(
    "text",
    [
        "empaque para uva de 1 kg (2 lb)",
        "bolsa 500g",
        "envase 188.5 x 119 x 126 mm",
        "cod: ab6000",
        "cod: cuvse6000l",
        "modelo tb500ml",
    ],
)
def test_weight_measures_and_codes_are_not_capacity(text: str) -> None:
    assert find_capacities(text) == frozenset()


def test_repeated_capacity_counts_once() -> None:
    assert find_capacities("termo 500ml tapa 500 ml") == {Decimal(500)}


def test_returns_every_distinct_capacity() -> None:
    assert find_capacities("set termo 500ml y vaso 1 l") == {
        Decimal(500),
        Decimal(1000),
    }


def test_capacity_is_a_whole_decimal() -> None:
    (capacity,) = find_capacities("vaso 24oz")
    assert isinstance(capacity, Decimal)
    assert capacity == capacity.to_integral_value()
