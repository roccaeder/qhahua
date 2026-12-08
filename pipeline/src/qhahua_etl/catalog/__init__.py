"""Lectura del catálogo que administra Rails: reglas, materiales y marcas."""

from qhahua_etl.catalog.models import Brand, Catalog, Material, Rule
from qhahua_etl.catalog.repository import CatalogRepository, PostgresCatalogRepository

__all__ = [
    "Brand",
    "Catalog",
    "CatalogRepository",
    "Material",
    "PostgresCatalogRepository",
    "Rule",
]
