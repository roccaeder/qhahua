"""Cuánto acierta la clasificación, contra filas etiquetadas a mano.

Sirve para decidir con datos si hace falta la IA (etapa D). Se corre en local:

    uv run python -m qhahua_etl.catalog.accuracy --organization acme etiquetas.csv

El CSV tiene las columnas `descripcion` y `subcategoria` (la correcta, por su
nombre). Las etiquetas reales no van al repo: es público.
"""

import argparse
import csv
import os
import sys
from collections.abc import Iterable, Mapping
from dataclasses import dataclass, field
from decimal import Decimal
from pathlib import Path

import psycopg
from psycopg.rows import TupleRow

from qhahua_etl.catalog.text import normalize

DESCRIPTION_COLUMN = "descripcion"
FAMILY_COLUMN = "subcategoria"
UNCLASSIFIED = "sin clasificar"

RESULTS_SQL = (
    "SELECT COALESCE(i.commercial_description, ''), f.name,"
    " i.classification_method, i.fob_usd"
    " FROM normalized_import_items i"
    " JOIN organizations o ON o.id = i.organization_id"
    " LEFT JOIN product_families f"
    "   ON f.id = i.product_family_id AND f.organization_id = i.organization_id"
    " WHERE o.slug = %s"
)


@dataclass(frozen=True, slots=True)
class ClassifiedRow:
    """Una fila tal como la dejó el sistema."""

    description: str
    family: str | None
    method: str | None
    fob_usd: Decimal | None


@dataclass(slots=True)
class Tally:
    rows: int = 0
    correct_rows: int = 0
    fob_usd: Decimal = Decimal(0)
    correct_fob_usd: Decimal = Decimal(0)

    def add(self, row: ClassifiedRow, *, correct: bool) -> None:
        fob = row.fob_usd or Decimal(0)
        self.rows += 1
        self.fob_usd += fob
        if correct:
            self.correct_rows += 1
            self.correct_fob_usd += fob

    @property
    def by_rows(self) -> Decimal:
        return _share(Decimal(self.correct_rows), Decimal(self.rows))

    @property
    def by_fob(self) -> Decimal:
        return _share(self.correct_fob_usd, self.fob_usd)


@dataclass(slots=True)
class Report:
    total: Tally = field(default_factory=Tally)
    by_method: dict[str, Tally] = field(default_factory=dict)
    # Etiquetas cuya descripción no aparece en las filas cargadas.
    missing: list[str] = field(default_factory=list)


def measure(labels: Mapping[str, str], rows: Iterable[ClassifiedRow]) -> Report:
    """Compara cada fila etiquetada con la subcategoría que le dio el sistema.

    Una fila sin subcategoría cuenta como error. Mayúsculas, tildes y espacios
    no importan, ni en la descripción ni en la subcategoría.
    """
    expected_by_key = {normalize(text): family for text, family in labels.items()}
    report = Report()
    seen: set[str] = set()
    for row in rows:
        key = normalize(row.description)
        expected = expected_by_key.get(key)
        if expected is None:
            continue
        seen.add(key)
        correct = row.family is not None and (
            normalize(row.family) == normalize(expected)
        )
        report.total.add(row, correct=correct)
        report.by_method.setdefault(row.method or UNCLASSIFIED, Tally()).add(
            row, correct=correct
        )
    report.missing = sorted(text for text in labels if normalize(text) not in seen)
    return report


def load_labels(path: Path) -> dict[str, str]:
    with path.open(newline="", encoding="utf-8-sig") as file:
        return {
            line[DESCRIPTION_COLUMN]: line[FAMILY_COLUMN].strip()
            for line in csv.DictReader(file)
            if line[FAMILY_COLUMN].strip()
        }


def load_rows(
    connection: psycopg.Connection[TupleRow], organization_slug: str
) -> list[ClassifiedRow]:
    return [
        ClassifiedRow(description, family, method, fob)
        for description, family, method, fob in connection.execute(
            RESULTS_SQL, (organization_slug,)
        )
    ]


def format_report(report: Report) -> str:
    lines = [f"{'':16}{'filas':>8}{'acierto':>10}{'FOB':>18}{'acierto FOB':>13}"]
    tallies = [("total", report.total), *sorted(report.by_method.items())]
    lines += [
        f"{name:16}{tally.rows:>8}{_percent(tally.by_rows):>10}"
        f"{tally.fob_usd:>18,.2f}{_percent(tally.by_fob):>13}"
        for name, tally in tallies
    ]
    if report.missing:
        missing = len(report.missing)
        lines.append(f"{missing} etiquetas no aparecen en las filas cargadas")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("labels", type=Path, help="CSV con descripcion,subcategoria")
    parser.add_argument("--organization", required=True, help="slug de la empresa")
    parser.add_argument(
        "--database-url",
        default=os.environ.get("ETL_DATABASE_URL", "postgresql:///qhahua_development"),
    )
    args = parser.parse_args(argv)
    with psycopg.connect(args.database_url) as connection:
        rows = load_rows(connection, args.organization)
    sys.stdout.write(format_report(measure(load_labels(args.labels), rows)) + "\n")


def _share(part: Decimal, whole: Decimal) -> Decimal:
    return part / whole if whole else Decimal(0)


def _percent(share: Decimal) -> str:
    return f"{share * 100:.1f} %"


if __name__ == "__main__":
    main()
