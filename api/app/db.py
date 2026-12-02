"""Pool de conexiones a PostgreSQL (psycopg 3) y dependencia de FastAPI.

Las conexiones trabajan en modo autocommit y cada operación de escritura
abre su propio bloque `with conn.transaction():` (BEGIN ... COMMIT, o
ROLLBACK si algo falla). Así una petición de la API es exactamente una
transacción ACID, y el COMMIT ocurre antes de responder al cliente.
"""
from __future__ import annotations

from collections.abc import Iterator

import psycopg
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

from .config import config

pool = ConnectionPool(
    conninfo=config.conninfo,
    min_size=config.pool_min,
    max_size=config.pool_max,
    # application_name queda registrado en auditoria.bitacora.aplicacion
    kwargs={"autocommit": True, "row_factory": dict_row, "application_name": "api-ensayos-mx"},
    open=False,
)


def abrir() -> None:
    pool.open(wait=True, timeout=30)


def cerrar() -> None:
    pool.close()


def obtener_conexion() -> Iterator[psycopg.Connection]:
    """Dependencia de FastAPI: presta una conexión del pool durante la petición."""
    with pool.connection() as conn:
        yield conn
