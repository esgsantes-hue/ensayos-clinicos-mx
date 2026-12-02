"""
Fábrica de rutas CRUD a partir de la especificación de una tabla.

Para cada `Tabla` se generan:

    GET    /<recurso>                 listar (paginación, filtros de igualdad, ?buscar=)
    GET    /<recurso>/<llave>         obtener un renglón por su llave primaria
    POST   /<recurso>                 alta            -> 201 + encabezado Location
    PUT    /<recurso>/<llave>         reemplazo total de las columnas que no son llave
    PATCH  /<recurso>/<llave>         modificación parcial
    DELETE /<recurso>/<llave>         baja            -> 204

<llave> tiene tantos segmentos como columnas la llave primaria (p. ej.
/estudio-condiciones/NCT04467840/15). Las tablas puente, cuyas columnas son
todas llave, no tienen PUT/PATCH: un cambio es una baja más un alta.

Todo el SQL se arma con psycopg.sql (identificadores escapados) y los
valores viajan siempre como parámetros, nunca concatenados: no hay
inyección de SQL posible.
"""
from __future__ import annotations

import inspect
from typing import Annotated, Any, Generic, Optional, TypeVar
from urllib.parse import quote

import psycopg
from fastapi import APIRouter, Depends, HTTPException, Path, Query, Response, status
from psycopg import sql
from pydantic import BaseModel, ConfigDict, Field, create_model

from .db import obtener_conexion
from .tablas import Col, Tabla

ESQUEMA = "ensayos"
LIMITE_DEFECTO, LIMITE_MAX = 50, 500
KW = inspect.Parameter.KEYWORD_ONLY

M = TypeVar("M")


class Pagina(BaseModel, Generic[M]):
    total: int = Field(description="Renglones que cumplen los filtros")
    limite: int
    desplazamiento: int
    datos: list[M]


class Error(BaseModel):
    detail: str
    sqlstate: str | None = None
    restriccion: str | None = None


RESPUESTAS_ERROR = {
    404: {"model": Error, "description": "No existe un renglón con esa llave"},
    409: {"model": Error, "description": "Viola una llave primaria, UNIQUE o llave foránea"},
    422: {"model": Error, "description": "Datos inválidos (tipo, dominio o CHECK de la base)"},
}


# ---------------------------------------------------------------- modelos
def _camel(nombre: str) -> str:
    return "".join(p.capitalize() for p in nombre.split("_"))


def _campo(c: Col, *, opcional: bool, con_restricciones: bool = True) -> tuple[Any, Any]:
    tipo = Annotated[c.tipo, Field(**c.restr)] if (con_restricciones and c.restr) else c.tipo
    if c.nulo:
        tipo = Optional[tipo]
    extra = {"examples": [c.ejemplo]} if c.ejemplo is not None else {}
    if c.nulo or opcional:
        return tipo, Field(default=None, **extra)
    return tipo, Field(..., **extra)


def modelos(t: Tabla) -> dict[str, type[BaseModel] | None]:
    """Modelos de Pydantic de la tabla: lectura, alta, reemplazo y parcial."""
    base = _camel(t.nombre)
    estricto = ConfigDict(extra="forbid")   # una columna desconocida (o la de identidad) es un 422
    leer = create_model(base, **{c.nombre: _campo(c, opcional=False, con_restricciones=False)
                                 for c in t.columnas})
    crear = create_model(f"{base}Alta", __config__=estricto,
                         **{c.nombre: _campo(c, opcional=False) for c in t.insertables})
    if not t.modificables:
        return {"leer": leer, "crear": crear, "reemplazar": None, "parcial": None}
    reemplazar = create_model(f"{base}Reemplazo", __config__=estricto,
                              **{c.nombre: _campo(c, opcional=False) for c in t.modificables})
    parcial = create_model(f"{base}Parcial", __config__=estricto,
                           **{c.nombre: _campo(c, opcional=True) for c in t.modificables})
    return {"leer": leer, "crear": crear, "reemplazar": reemplazar, "parcial": parcial}


# ------------------------------------------------------- parámetros de ruta
def _restricciones_param(c: Col) -> dict:
    return {k: v for k, v in c.restr.items() if k in ("pattern", "ge", "gt", "le", "lt",
                                                      "max_length", "min_length")}


def _p_ruta(c: Col) -> inspect.Parameter:
    ejemplos = {"examples": [c.ejemplo]} if c.ejemplo is not None else {}
    return inspect.Parameter(c.nombre, KW, annotation=Annotated[c.tipo, Path(**_restricciones_param(c), **ejemplos)])


def _p_filtro(c: Col) -> inspect.Parameter:
    return inspect.Parameter(c.nombre, KW, default=None, annotation=Annotated[
        Optional[c.tipo], Query(**_restricciones_param(c), description=f"Filtra por {c.nombre} (igualdad)")])


P_CONN = inspect.Parameter("conn", KW, annotation=Annotated[psycopg.Connection, Depends(obtener_conexion)])
P_RESPONSE = inspect.Parameter("response", KW, annotation=Response)
P_LIMITE = inspect.Parameter("limite", KW, default=LIMITE_DEFECTO, annotation=Annotated[
    int, Query(ge=1, le=LIMITE_MAX, description="Renglones por página")])
P_DESPL = inspect.Parameter("desplazamiento", KW, default=0, annotation=Annotated[
    int, Query(ge=0, description="Renglones a saltar (OFFSET)")])


def _p_cuerpo(modelo: type[BaseModel]) -> inspect.Parameter:
    return inspect.Parameter("datos", KW, annotation=modelo)


def _firmar(func, nombre: str, parametros: list[inspect.Parameter]):
    """FastAPI lee la firma de la función para saber qué parámetros esperar;
    aquí la construimos según las columnas de cada tabla."""
    func.__signature__ = inspect.Signature(parametros)
    func.__name__ = func.__qualname__ = nombre
    return func


def _escapar_like(texto: str) -> str:
    return texto.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


# ---------------------------------------------------------------- fábrica
def crear_router(t: Tabla) -> APIRouter:
    r = APIRouter(prefix=t.ruta, tags=[t.etiqueta])
    m = modelos(t)
    tabla_sql = sql.Identifier(ESQUEMA, t.nombre)
    cols_pk = [t.columna(c) for c in t.pk]
    where_pk = sql.SQL(" AND ").join(sql.SQL("{} = %s").format(sql.Identifier(c)) for c in t.pk)
    orden_pk = sql.SQL(", ").join(map(sql.Identifier, t.pk))

    segmentos = [f"{{{c.nombre}}}" for c in cols_pk]
    ultimo = cols_pk[-1]
    if ultimo.tipo is str and "pattern" not in ultimo.restr:
        segmentos[-1] = f"{{{ultimo.nombre}:path}}"   # texto libre: puede traer "/" (codificado %2F)
    ruta_llave = "/" + "/".join(segmentos)
    p_llave = [_p_ruta(c) for c in cols_pk]
    texto_llave = ", ".join(t.pk)

    def _valores_llave(kw: dict) -> list:
        return [kw[c] for c in t.pk]

    def _no_existe(kw: dict) -> HTTPException:
        llave = ", ".join(f"{c}={kw[c]!r}" for c in t.pk)
        return HTTPException(status.HTTP_404_NOT_FOUND, f"No existe {t.nombre} con {llave}")

    def _ubicacion(fila: dict) -> str:
        return t.ruta + "/" + "/".join(quote(str(fila[c]).strip(), safe="") for c in t.pk)

    # ---------------- GET /recurso
    def listar(**kw):
        conn = kw.pop("conn")
        limite, despl, buscar = kw.pop("limite"), kw.pop("desplazamiento"), kw.pop("buscar", None)
        condiciones, valores = [], []
        for nombre, valor in kw.items():
            if valor is not None:
                condiciones.append(sql.SQL("{} = %s").format(sql.Identifier(nombre)))
                valores.append(valor)
        if buscar:
            condiciones.append(sql.SQL("unaccent({}) ILIKE unaccent(%s)").format(sql.Identifier(t.buscar)))
            valores.append(f"%{_escapar_like(buscar)}%")
        where = (sql.SQL(" WHERE ") + sql.SQL(" AND ").join(condiciones)) if condiciones else sql.SQL("")
        total = conn.execute(sql.SQL("SELECT count(*) AS n FROM {}{}").format(tabla_sql, where),
                             valores).fetchone()["n"]
        filas = conn.execute(sql.SQL("SELECT * FROM {}{} ORDER BY {} LIMIT %s OFFSET %s")
                             .format(tabla_sql, where, orden_pk), [*valores, limite, despl]).fetchall()
        return {"total": total, "limite": limite, "desplazamiento": despl, "datos": filas}

    p_listar = [P_CONN, P_LIMITE, P_DESPL, *(_p_filtro(t.columna(f)) for f in t.filtros)]
    if t.buscar:
        p_listar.append(inspect.Parameter("buscar", KW, default=None, annotation=Annotated[
            Optional[str], Query(min_length=2, description=f"Texto contenido en {t.buscar} "
                                                            "(sin distinguir mayúsculas ni acentos)")]))
    r.add_api_route("", _firmar(listar, f"listar_{t.nombre}", p_listar), methods=["GET"],
                    response_model=Pagina[m["leer"]], summary=f"Listar {t.nombre}",
                    description=t.descripcion)

    # ---------------- GET /recurso/{llave}
    def obtener(**kw):
        fila = kw.pop("conn").execute(sql.SQL("SELECT * FROM {} WHERE {}").format(tabla_sql, where_pk),
                                      _valores_llave(kw)).fetchone()
        if fila is None:
            raise _no_existe(kw)
        return fila

    r.add_api_route(ruta_llave, _firmar(obtener, f"obtener_{t.nombre}", [P_CONN, *p_llave]),
                    methods=["GET"], response_model=m["leer"], summary=f"Obtener {t.nombre} por ({texto_llave})",
                    responses={404: RESPUESTAS_ERROR[404]})

    # ---------------- POST /recurso
    def crear(**kw):
        conn, datos, response = kw.pop("conn"), kw.pop("datos"), kw.pop("response")
        valores = datos.model_dump()
        consulta = sql.SQL("INSERT INTO {} ({}) VALUES ({}) RETURNING *").format(
            tabla_sql, sql.SQL(", ").join(map(sql.Identifier, valores)),
            sql.SQL(", ").join([sql.Placeholder()] * len(valores)))
        with conn.transaction():
            fila = conn.execute(consulta, list(valores.values())).fetchone()
        response.headers["Location"] = _ubicacion(fila)
        return fila

    r.add_api_route("", _firmar(crear, f"crear_{t.nombre}", [P_CONN, P_RESPONSE, _p_cuerpo(m["crear"])]),
                    methods=["POST"], response_model=m["leer"], status_code=status.HTTP_201_CREATED,
                    summary=f"Alta en {t.nombre}", responses={409: RESPUESTAS_ERROR[409], 422: RESPUESTAS_ERROR[422]})

    # ---------------- PUT / PATCH /recurso/{llave}
    if m["reemplazar"] is not None:
        def _actualizar(conn, kw: dict, cambios: dict):
            asignaciones = sql.SQL(", ").join(sql.SQL("{} = %s").format(sql.Identifier(c)) for c in cambios)
            consulta = sql.SQL("UPDATE {} SET {} WHERE {} RETURNING *").format(tabla_sql, asignaciones, where_pk)
            with conn.transaction():
                fila = conn.execute(consulta, [*cambios.values(), *_valores_llave(kw)]).fetchone()
            if fila is None:
                raise _no_existe(kw)
            return fila

        def reemplazar(**kw):
            conn, datos = kw.pop("conn"), kw.pop("datos")
            return _actualizar(conn, kw, datos.model_dump())

        def modificar(**kw):
            conn, datos = kw.pop("conn"), kw.pop("datos")
            cambios = datos.model_dump(exclude_unset=True)
            if not cambios:
                raise HTTPException(422, "El cuerpo no trae columnas para modificar")
            return _actualizar(conn, kw, cambios)

        errores = {k: RESPUESTAS_ERROR[k] for k in (404, 409, 422)}
        r.add_api_route(ruta_llave, _firmar(reemplazar, f"reemplazar_{t.nombre}",
                                            [P_CONN, *p_llave, _p_cuerpo(m["reemplazar"])]),
                        methods=["PUT"], response_model=m["leer"], responses=errores,
                        summary=f"Reemplazar {t.nombre} (todas las columnas que no son llave)")
        r.add_api_route(ruta_llave, _firmar(modificar, f"modificar_{t.nombre}",
                                            [P_CONN, *p_llave, _p_cuerpo(m["parcial"])]),
                        methods=["PATCH"], response_model=m["leer"], responses=errores,
                        summary=f"Modificar parcialmente {t.nombre}")

    # ---------------- DELETE /recurso/{llave}
    def borrar(**kw):
        conn = kw.pop("conn")
        with conn.transaction():
            cur = conn.execute(sql.SQL("DELETE FROM {} WHERE {}").format(tabla_sql, where_pk), _valores_llave(kw))
        if cur.rowcount == 0:
            raise _no_existe(kw)
        return Response(status_code=status.HTTP_204_NO_CONTENT)

    r.add_api_route(ruta_llave, _firmar(borrar, f"borrar_{t.nombre}", [P_CONN, *p_llave]),
                    methods=["DELETE"], status_code=status.HTTP_204_NO_CONTENT, response_class=Response,
                    summary=f"Baja en {t.nombre}",
                    responses={404: RESPUESTAS_ERROR[404], 409: RESPUESTAS_ERROR[409]})
    return r
