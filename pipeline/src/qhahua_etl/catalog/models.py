"""Lo que la clasificación necesita del catálogo de una empresa.

Son objetos inmutables: el worker los lee una vez por carga y no los modifica.
"""

from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class Rule:
    """Si la descripción contiene estas palabras, la fila es de esta familia.

    `keywords` viene sin mayúsculas ni tildes (columna `match_key` en Rails).
    """

    keywords: str
    product_family_id: int


@dataclass(frozen=True, slots=True)
class Material:
    id: int
    name: str


@dataclass(frozen=True, slots=True)
class Brand:
    id: int
    name: str


@dataclass(frozen=True, slots=True)
class Catalog:
    rules: tuple[Rule, ...]
    materials: tuple[Material, ...]
    brands: tuple[Brand, ...]
