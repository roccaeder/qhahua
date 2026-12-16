"""Catálogo de la empresa en el worker: lectura, extracción y clasificación."""

from qhahua_etl.catalog.classification import (
    Ambiguous,
    Classification,
    ClassificationStrategy,
    Classifier,
    Match,
    Method,
    ReviewReason,
    RuleStrategy,
    SimilarityStrategy,
    Verdict,
)
from qhahua_etl.catalog.extraction import (
    Attribute,
    AttributeExtractor,
    ExtractedAttributes,
)
from qhahua_etl.catalog.models import Brand, Catalog, Family, Material, Rule
from qhahua_etl.catalog.repository import CatalogRepository, PostgresCatalogRepository
from qhahua_etl.catalog.text import normalize

__all__ = [
    "Ambiguous",
    "Attribute",
    "AttributeExtractor",
    "Brand",
    "Catalog",
    "CatalogRepository",
    "Classification",
    "ClassificationStrategy",
    "Classifier",
    "ExtractedAttributes",
    "Family",
    "Match",
    "Material",
    "Method",
    "PostgresCatalogRepository",
    "ReviewReason",
    "Rule",
    "RuleStrategy",
    "SimilarityStrategy",
    "Verdict",
    "normalize",
]
