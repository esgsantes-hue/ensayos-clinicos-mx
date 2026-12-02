"""
API REST (FastAPI) sobre el esquema normalizado `ensayos` de la base ensayos_mx.

Ejecutar desde la carpeta api/:
    uvicorn app.main:app --reload --port 8000
Documentación interactiva: http://localhost:8000/docs
"""
from __future__ import annotations

from contextlib import asynccontextmanager

import psycopg
from fastapi import Depends, FastAPI, Request
from fastapi.responses import JSONResponse
from psycopg import errors as pg

from . import db
from .crud import crear_router
from .routers import consultas
from .tablas import TABLAS


@asynccontextmanager
async def ciclo_de_vida(app: FastAPI):
    db.abrir()
    yield
    db.cerrar()


DESCRIPCION = """
CRUD sobre las **25 tablas** del esquema en cuarta forma normal (4NF) construido a partir
de los estudios clínicos con sede en México registrados en ClinicalTrials.gov.

* Cada tabla tiene `GET` (lista paginada y por llave), `POST`, `PUT`, `PATCH` y `DELETE`.
  Las tablas puente (todas sus columnas son llave) no tienen `PUT`/`PATCH`.
* Una petición = una transacción. Los errores de PostgreSQL se traducen a HTTP:
  llave duplicada o llave foránea → **409**, `CHECK`/`NOT NULL`/tipo → **422**.
* Cada alta, cambio o baja queda en la bitácora inmutable (`/auditoria/bitacora`).
"""

app = FastAPI(title="API · Estudios clínicos con sede en México", version="1.0.0",
              description=DESCRIPCION, lifespan=ciclo_de_vida)

for tabla in TABLAS:
    app.include_router(crear_router(tabla))
app.include_router(consultas.router)


@app.get("/salud", tags=["Servicio"], summary="Verifica la conexión con PostgreSQL")
def salud(conn: psycopg.Connection = Depends(db.obtener_conexion)):
    fila = conn.execute("SELECT version() AS version, current_database() AS base, "
                        "(SELECT count(*) FROM ensayos.estudio) AS estudios").fetchone()
    return {"estado": "ok", **fila}


# ------------------------------------------- errores de PostgreSQL -> HTTP
def _error(exc: psycopg.Error, codigo: int) -> JSONResponse:
    diag = exc.diag
    detalle = diag.message_primary or str(exc)
    if diag.message_detail:
        detalle += f" — {diag.message_detail}"
    return JSONResponse(status_code=codigo, content={
        "detail": detalle, "sqlstate": exc.sqlstate, "restriccion": diag.constraint_name})


@app.exception_handler(pg.UniqueViolation)
def _duplicado(_: Request, exc: pg.UniqueViolation):          # 23505
    return _error(exc, 409)


@app.exception_handler(pg.ForeignKeyViolation)
def _llave_foranea(_: Request, exc: pg.ForeignKeyViolation):  # 23503
    return _error(exc, 409)


@app.exception_handler(pg.IntegrityError)
def _integridad(_: Request, exc: pg.IntegrityError):          # 23514 CHECK, 23502 NOT NULL, ...
    return _error(exc, 422)


@app.exception_handler(pg.DataError)
def _datos(_: Request, exc: pg.DataError):                    # 22xxx: fuera de rango, texto demasiado largo
    return _error(exc, 422)
