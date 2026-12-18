import json
from typing import Any

import pytest

from qhahua_etl.exports.records_filter import InvalidFilter, where_clause
from qhahua_etl.exports.repository import PostgresExportRowRepository
from qhahua_etl.shared.contracts import CONTRACTS_DIR
from tests.catalog_seed import CatalogSeed
from tests.conftest import Connection, add_batch

# Los mismos casos que recorre test/queries/records/shared_filter_cases_test.rb:
# la pantalla y el Excel deben traer exactamente las mismas filas.
FIXTURE: dict[str, Any] = json.loads(
    (CONTRACTS_DIR / "fixtures" / "records_filter.json").read_text(encoding="utf-8")
)
FAMILY = "@family"


@pytest.mark.parametrize("case", FIXTURE["cases"], ids=lambda case: case["name"])
def test_same_rows_as_rails(
    db: Connection, seed: CatalogSeed, case: dict[str, Any]
) -> None:
    organization_id = seed.organization("Andes Hogar")
    family_id = seed.family(organization_id, "Termo")
    batch_id = add_batch(db, organization_id)
    for excel_row, row in enumerate(FIXTURE["rows"], start=7):
        db.execute(
            "INSERT INTO normalized_import_items (organization_id, import_batch_id,"
            " excel_row, commercial_description, declared_on, supplier_name,"
            " origin_country, tariff_code, out_of_market, product_family_id,"
            " created_at, updated_at)"
            " VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, now(), now())",
            (
                organization_id,
                batch_id,
                excel_row,
                row["ref"],
                row["declared_on"],
                row["supplier_name"],
                row["origin_country"],
                row["tariff_code"],
                row["out_of_market"],
                family_id if row["classified"] else None,
            ),
        )
    filter_params = {
        key: str(family_id) if value == FAMILY else value
        for key, value in case["filter"].items()
    }

    rows = PostgresExportRowRepository(db).rows(organization_id, filter_params)

    assert rows["commercial_description"].to_list() == case["expected"]


def test_another_organization_rows_never_come(
    db: Connection, seed: CatalogSeed
) -> None:
    owner = seed.organization("Andes Hogar")
    other = seed.organization("Pacifico Menaje")
    batch_id = add_batch(db, other)
    db.execute(
        "INSERT INTO normalized_import_items (organization_id, import_batch_id,"
        " excel_row, commercial_description, created_at, updated_at)"
        " VALUES (%s, %s, 7, 'AJENA', now(), now())",
        (other, batch_id),
    )

    assert PostgresExportRowRepository(db).rows(owner, {}).is_empty()


@pytest.mark.parametrize(
    "filter_params",
    [
        {"color": "rojo"},
        {"from": "2026-02-31"},
        {"family_id": "tres"},
        {"classification": "todas"},
    ],
    ids=[
        "campo desconocido",
        "fecha imposible",
        "subcategoría no numérica",
        "clasificación desconocida",
    ],
)
def test_an_invalid_filter_fails_without_retrying(
    filter_params: dict[str, str],
) -> None:
    with pytest.raises(InvalidFilter):
        where_clause(filter_params)
