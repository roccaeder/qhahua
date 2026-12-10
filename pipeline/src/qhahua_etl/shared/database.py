"""Conexión a PostgreSQL con las mismas reglas de sesión que Rails."""

import psycopg
from psycopg.rows import TupleRow

# Rails guarda las fechas (timestamp sin zona) en UTC y su sesión corre en UTC.
# Si el worker usara la zona del sistema, now() no coincidiría con esas fechas:
# en Lima (UTC-5) un trabajo recién encolado parecería estar 5 horas en el futuro.
# Se fija con SET después de conectar porque PGTZ le gana a las opciones de arranque.
SET_SESSION_TIMEZONE = "SET TIME ZONE 'UTC'"


def connect(url: str) -> psycopg.Connection[TupleRow]:
    """Abre una conexión en autocommit, con la sesión en la zona de Rails."""
    connection = psycopg.connect(url, autocommit=True)
    connection.execute(SET_SESSION_TIMEZONE)
    return connection
