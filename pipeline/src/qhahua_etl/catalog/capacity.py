"""Capacidad escrita en la descripción ("24OZ", "1.9 LT", "500 ml"), en mililitros."""

import re
from decimal import ROUND_HALF_UP, Decimal

ML_PER_LITER = Decimal(1000)
# Onza líquida estadounidense, la que usan los proveedores de termos.
ML_PER_US_FLUID_OUNCE = Decimal("29.5735295625")
WHOLE_ML = Decimal(1)

_ML_PER_UNIT = {
    "ml": Decimal(1),
    "cc": Decimal(1),
    "l": ML_PER_LITER,
    "lt": ML_PER_LITER,
    "lts": ML_PER_LITER,
    "litro": ML_PER_LITER,
    "litros": ML_PER_LITER,
    "oz": ML_PER_US_FLUID_OUNCE,
}

# Un número (la coma es decimal: "1,5 L") pegado o separado por espacios de su
# unidad. "fl oz" cuenta como "oz"; en "6x500ml" la capacidad es 500 ml.
# No toma "12lbs" (la unidad debe terminar ahí), un pedazo de "1.9" o "1,5", ni
# un número pegado a letras: en el código "cuvse6000l" no hay 6000 litros. La
# única letra permitida antes es la "x" de los paquetes ("6x500ml").
_CAPACITY = re.compile(
    r"(?<![\d.,a-wyz])(?P<amount>\d+(?:[.,]\d+)?)\s*(?:fl\.?\s*)?(?P<unit>"
    + "|".join(sorted(_ML_PER_UNIT, key=len, reverse=True))
    + r")(?![a-z])"
)


def find_capacities(normalized_text: str) -> frozenset[Decimal]:
    """Todas las capacidades distintas del texto ya normalizado, en ml enteros."""
    return frozenset(
        _to_ml(match["amount"], match["unit"])
        for match in _CAPACITY.finditer(normalized_text)
    )


def _to_ml(amount: str, unit: str) -> Decimal:
    milliliters = Decimal(amount.replace(",", ".")) * _ML_PER_UNIT[unit]
    return milliliters.quantize(WHOLE_ML, rounding=ROUND_HALF_UP)
