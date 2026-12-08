"""Material, capacidad y marca de cada fila, leídos de su descripción."""

import re
from collections.abc import Iterable, Set
from dataclasses import dataclass
from decimal import Decimal
from enum import StrEnum
from typing import Protocol

from qhahua_etl.catalog.capacity import find_capacities
from qhahua_etl.catalog.models import Catalog
from qhahua_etl.catalog.text import normalize


class Attribute(StrEnum):
    CAPACITY = "capacity"
    MATERIAL = "material"
    BRAND = "brand"


@dataclass(frozen=True, slots=True)
class ExtractedAttributes:
    """Lo que se pudo leer de una descripción.

    Un valor vacío significa que no apareció o que apareció más de uno distinto;
    en el segundo caso el atributo está en `ambiguous` para revisarlo.
    """

    capacity_ml: Decimal | None
    material_id: int | None
    brand_id: int | None
    ambiguous: frozenset[Attribute]


class Named(Protocol):
    @property
    def id(self) -> int: ...

    @property
    def name(self) -> str: ...


class NameMatcher:
    """Busca nombres del catálogo como palabras completas dentro del texto."""

    def __init__(self, entries: Iterable[Named]) -> None:
        self._patterns = [
            (entry.id, re.compile(rf"(?<![a-z0-9]){re.escape(key)}(?![a-z0-9])"))
            for entry in entries
            if (key := normalize(entry.name))
        ]

    def find(self, normalized_text: str) -> frozenset[int]:
        """Ids que aparecen. Si un nombre está dentro de otro más largo que
        también aparece ("acero" en "acero inoxidable"), cuenta solo el largo."""
        spans = [
            (entry_id, match.span())
            for entry_id, pattern in self._patterns
            if (match := pattern.search(normalized_text))
        ]
        return frozenset(
            entry_id
            for entry_id, span in spans
            if not any(_contains(other, span) for _, other in spans if other != span)
        )


class AttributeExtractor:
    """Lee los atributos de las descripciones con el catálogo de una empresa."""

    def __init__(self, catalog: Catalog) -> None:
        self._materials = NameMatcher(catalog.materials)
        self._brands = NameMatcher(catalog.brands)

    def extract(self, description: str) -> ExtractedAttributes:
        text = normalize(description)
        capacities = find_capacities(text)
        materials = self._materials.find(text)
        brands = self._brands.find(text)
        found: dict[Attribute, Set[object]] = {
            Attribute.CAPACITY: capacities,
            Attribute.MATERIAL: materials,
            Attribute.BRAND: brands,
        }
        return ExtractedAttributes(
            capacity_ml=_single(capacities),
            material_id=_single(materials),
            brand_id=_single(brands),
            ambiguous=frozenset(
                attribute for attribute, values in found.items() if len(values) > 1
            ),
        )


def _single[T](values: Set[T]) -> T | None:
    return next(iter(values)) if len(values) == 1 else None


def _contains(outer: tuple[int, int], inner: tuple[int, int]) -> bool:
    return outer[0] <= inner[0] and inner[1] <= outer[1]
