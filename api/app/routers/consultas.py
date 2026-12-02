"""
Rutas de solo lectura que van más allá del CRUD por tabla:

* /estudios/{nct_id}/detalle  reconstruye el registro original a partir
  de las tablas en 4NF (las reuniones inversas a los cortes de Fagin).
* /analisis/...               expone las vistas del esquema `analisis`
  (vista enriquecida y vista materializada por entidad).
* /auditoria/bitacora         consulta la bitácora inmutable que llenan los
  disparadores con cada cambio hecho por la API.
"""
from __future__ import annotations

import datetime as dt
from typing import Annotated, Any, Literal, Optional

import psycopg
from fastapi import APIRouter, Depends, HTTPException, Path, Query
from pydantic import BaseModel

from ..crud import Pagina
from ..db import obtener_conexion

Conn = Annotated[psycopg.Connection, Depends(obtener_conexion)]
NctId = Annotated[str, Path(pattern=r"^NCT\d{8}$", examples=["NCT04467840"])]

router = APIRouter()

# ------------------------------------------------------------------ detalle
DETALLE = """
SELECT to_jsonb(e) || jsonb_build_object(
    'estatus',     (SELECT descripcion FROM ensayos.estatus_estudio WHERE codigo = e.estatus_codigo),
    'patrocinador', jsonb_build_object('organizacion_id', o.organizacion_id, 'nombre', o.nombre,
                                       'clase', o.clase_codigo),
    'condiciones', (SELECT coalesce(jsonb_agg(c.nombre ORDER BY c.nombre), '[]')
                      FROM ensayos.estudio_condicion ec JOIN ensayos.condicion c USING (condicion_id)
                     WHERE ec.nct_id = e.nct_id),
    'intervenciones', (SELECT coalesce(jsonb_agg(jsonb_build_object('tipo', i.tipo_codigo, 'nombre', i.nombre)
                                                ORDER BY i.tipo_codigo, i.nombre), '[]')
                         FROM ensayos.estudio_intervencion ei JOIN ensayos.intervencion i USING (intervencion_id)
                        WHERE ei.nct_id = e.nct_id),
    'colaboradores', (SELECT coalesce(jsonb_agg(org.nombre ORDER BY org.nombre), '[]')
                        FROM ensayos.estudio_colaborador co JOIN ensayos.organizacion org USING (organizacion_id)
                       WHERE co.nct_id = e.nct_id),
    'fases', (SELECT coalesce(jsonb_agg(f.codigo ORDER BY f.orden), '[]')
                FROM ensayos.estudio_fase ef JOIN ensayos.fase f ON f.codigo = ef.fase_codigo
               WHERE ef.nct_id = e.nct_id),
    'grupos_edad', (SELECT coalesce(jsonb_agg(g.codigo ORDER BY g.edad_minima), '[]')
                      FROM ensayos.estudio_grupo_edad eg JOIN ensayos.grupo_edad g ON g.codigo = eg.grupo_codigo
                     WHERE eg.nct_id = e.nct_id),
    'roles_enmascarados', (SELECT coalesce(jsonb_agg(rol ORDER BY rol), '[]')
                             FROM ensayos.estudio_rol_enmascarado WHERE nct_id = e.nct_id),
    'identificadores_secundarios', (SELECT coalesce(jsonb_agg(identificador ORDER BY identificador), '[]')
                                      FROM ensayos.identificador_secundario WHERE nct_id = e.nct_id),
    'medidas_resultado', (SELECT coalesce(jsonb_agg(jsonb_build_object('tipo', tipo, 'orden', orden,
                                                                       'descripcion', descripcion)
                                                    ORDER BY tipo, orden), '[]')
                            FROM ensayos.medida_resultado WHERE nct_id = e.nct_id),
    'documentos', (SELECT coalesce(jsonb_agg(jsonb_build_object('tipo', tipo, 'etiqueta', etiqueta, 'url', url)
                                             ORDER BY url), '[]')
                     FROM ensayos.documento WHERE nct_id = e.nct_id),
    'sedes', (SELECT coalesce(jsonb_agg(jsonb_build_object(
                         'sede_id', s.sede_id, 'pais', p.nombre, 'descripcion', s.descripcion,
                         'institucion', sm.institucion, 'ciudad', ci.nombre, 'entidad', en.nombre,
                         'codigo_postal', sm.codigo_postal)
                     ORDER BY (p.nombre <> 'Mexico'), p.nombre, s.descripcion), '[]')
                FROM ensayos.estudio_sede es
                JOIN ensayos.sede s USING (sede_id)
                JOIN ensayos.pais p USING (pais_id)
                LEFT JOIN ensayos.sede_mexico sm USING (sede_id)
                LEFT JOIN ensayos.ciudad ci USING (ciudad_id)
                LEFT JOIN ensayos.entidad_federativa en ON en.clave = ci.clave_entidad
               WHERE es.nct_id = e.nct_id)
) AS detalle
  FROM ensayos.estudio e
  JOIN ensayos.organizacion o ON o.organizacion_id = e.patrocinador_id
 WHERE e.nct_id = %s
"""


@router.get("/estudios/{nct_id}/detalle", tags=["Estudios y organizaciones"],
            summary="Estudio con todas sus listas (reconstrucción del registro original)",
            response_model=dict[str, Any])
def detalle_estudio(nct_id: NctId, conn: Conn):
    fila = conn.execute(DETALLE, [nct_id]).fetchone()
    if fila is None:
        raise HTTPException(404, f"No existe estudio con nct_id={nct_id!r}")
    return fila["detalle"]


# ------------------------------------------------------------------ análisis
class ResumenEntidad(BaseModel):
    clave: str
    entidad: str
    poblacion_2020: Optional[int]
    estudios: int
    participaciones_sede: int
    sedes: int
    estudios_por_millon_hab: Optional[float]


@router.get("/analisis/entidades", tags=["Análisis (solo lectura)"], response_model=list[ResumenEntidad],
            summary="Estudios por entidad federativa (vista materializada)")
def resumen_entidades(conn: Conn, orden: Literal["clave", "estudios", "por_millon"] = "estudios"):
    columna = {"clave": "clave", "estudios": "estudios DESC",
               "por_millon": "estudios_por_millon_hab DESC NULLS LAST"}[orden]
    return conn.execute(f"SELECT * FROM analisis.mv_resumen_entidad ORDER BY {columna}, clave").fetchall()


@router.post("/analisis/entidades/refrescar", tags=["Análisis (solo lectura)"],
             summary="REFRESH MATERIALIZED VIEW CONCURRENTLY (tras cambios en estudios o sedes)")
def refrescar_entidades(conn: Conn):
    inicio = dt.datetime.now()
    conn.execute("REFRESH MATERIALIZED VIEW CONCURRENTLY analisis.mv_resumen_entidad")
    return {"vista": "analisis.mv_resumen_entidad",
            "segundos": round((dt.datetime.now() - inicio).total_seconds(), 3)}


class EstudioEnriquecido(BaseModel):
    nct_id: str
    titulo: str
    estatus_codigo: str
    es_activo: bool
    tipo_estudio_codigo: str
    patrocinador: str
    clase_patrocinador: Optional[str]
    sector: str
    participantes: Optional[int]
    fecha_inicio: Optional[dt.date]
    anio_inicio: Optional[int]
    fecha_registro: dt.date
    duracion_meses: Optional[int]
    registro_prospectivo: Optional[bool]
    dias_inicio_a_registro: Optional[int]
    tiene_resultados: bool
    dias_fin_a_resultados: Optional[int]
    aleatorizado: Optional[bool]
    doble_ciego_o_mas: Optional[bool]
    fases: Optional[str]
    fase_mayor: Optional[str]
    sedes_total: int
    sedes_mexico: int
    paises: int
    multinacional: bool
    pct_sedes_mexico: Optional[float]


@router.get("/analisis/estudios", tags=["Análisis (solo lectura)"], response_model=Pagina[EstudioEnriquecido],
            summary="Estudios con atributos enriquecidos (vista analisis.v_estudio)")
def estudios_enriquecidos(conn: Conn,
                          sector: Annotated[Optional[Literal["Industria", "No industria"]], Query()] = None,
                          anio_inicio: Annotated[Optional[int], Query(ge=1990, le=2100)] = None,
                          multinacional: Optional[bool] = None,
                          area: Annotated[Optional[str], Query(description="Área terapéutica, p. ej. Oncología")] = None,
                          limite: Annotated[int, Query(ge=1, le=500)] = 50,
                          desplazamiento: Annotated[int, Query(ge=0)] = 0):
    condiciones, valores = ["TRUE"], []
    for columna, valor in (("sector", sector), ("anio_inicio", anio_inicio), ("multinacional", multinacional)):
        if valor is not None:
            condiciones.append(f"{columna} = %s")
            valores.append(valor)
    if area:
        condiciones.append("nct_id IN (SELECT nct_id FROM analisis.v_estudio_area WHERE area = %s)")
        valores.append(area)
    where = " AND ".join(condiciones)
    total = conn.execute(f"SELECT count(*) AS n FROM analisis.v_estudio WHERE {where}", valores).fetchone()["n"]
    filas = conn.execute(f"SELECT * FROM analisis.v_estudio WHERE {where} ORDER BY nct_id LIMIT %s OFFSET %s",
                         [*valores, limite, desplazamiento]).fetchall()
    return {"total": total, "limite": limite, "desplazamiento": desplazamiento, "datos": filas}


# ------------------------------------------------------------------ auditoría
class Movimiento(BaseModel):
    id: int
    tabla: str
    operacion: str
    estado_previo: Optional[dict[str, Any]]
    estado_nuevo: Optional[dict[str, Any]]
    usuario_db: str
    aplicacion: Optional[str]
    transaccion: int
    momento: dt.datetime


@router.get("/auditoria/bitacora", tags=["Auditoría (solo lectura)"], response_model=list[Movimiento],
            summary="Últimos movimientos registrados por los disparadores de auditoría")
def bitacora(conn: Conn, tabla: Optional[str] = None,
             operacion: Optional[Literal["INSERT", "UPDATE", "DELETE"]] = None,
             limite: Annotated[int, Query(ge=1, le=500)] = 50):
    condiciones, valores = ["TRUE"], []
    if tabla:
        condiciones.append("tabla = %s")
        valores.append(tabla)
    if operacion:
        condiciones.append("operacion = %s")
        valores.append(operacion)
    return conn.execute(f"""SELECT id, tabla, operacion, estado_previo, estado_nuevo, usuario_db,
                                   aplicacion, transaccion, momento
                              FROM auditoria.bitacora WHERE {' AND '.join(condiciones)}
                             ORDER BY id DESC LIMIT %s""", [*valores, limite]).fetchall()
