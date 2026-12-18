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
class Family:
    """Una subcategoría (en la interfaz) y el nombre de su categoría.

    `name` es "Categoría Subcategoría": sirve para comparar un grupo de
    descripciones con lo que ya existe en el catálogo.
    """

    id: int
    name: str


@dataclass(frozen=True, slots=True)
class Decision:
    """La subcategoría que una persona eligió para una descripción en la
    revisión (tabla description_decisions, la escribe Rails)."""

    description: str
    # None es "no clasificar": queda sin subcategoría y no vuelve a la revisión.
    product_family_id: int | None
    # Fuera de mercado: sigue clasificada, pero se puede filtrar.
    out_of_market: bool = False


@dataclass(frozen=True, slots=True)
class Catalog:
    rules: tuple[Rule, ...]
    materials: tuple[Material, ...]
    brands: tuple[Brand, ...]
    families: tuple[Family, ...] = ()
    decisions: tuple[Decision, ...] = ()
