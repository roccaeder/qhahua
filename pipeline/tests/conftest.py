import os
from collections.abc import Iterator

import psycopg
import pytest
from psycopg.rows import TupleRow

# La base de test de Rails: sus tablas las crea `bin/rails db:test:prepare`.
DEFAULT_TEST_DATABASE_URL = "postgresql:///qhahua_test"


@pytest.fixture
def db() -> Iterator[psycopg.Connection[TupleRow]]:
    """Conexión cuya transacción se deshace al final: el test no deja datos."""
    url = os.environ.get("ETL_TEST_DATABASE_URL", DEFAULT_TEST_DATABASE_URL)
    with psycopg.connect(url) as connection:
        try:
            yield connection
        finally:
            connection.rollback()
