"""
Pruebas de la API contra la base real (ensayos_mx). Cada prueba crea sus
propios datos con llaves reservadas (NCT999999xx, nombres con "(API)") y los
borra al terminar, de modo que la base queda como estaba. Los movimientos sí
quedan en auditoria.bitacora: es inmutable por diseño.

Ejecutar desde api/:   pytest
"""
from __future__ import annotations

from urllib.parse import quote

import psycopg
import pytest
from fastapi.testclient import TestClient

from app.config import config
from app.main import app

NCT = "NCT99999901"
ORG = "Organización de prueba (API)"
COND = "Condición de prueba (API)"
TIPO = "PRUEBA_API"


def _limpiar() -> None:
    with psycopg.connect(config.conninfo, autocommit=True) as c:
        c.execute("DELETE FROM ensayos.estudio WHERE nct_id LIKE 'NCT999999__'")
        c.execute("DELETE FROM ensayos.sede WHERE descripcion LIKE '%(API)%'")
        c.execute("DELETE FROM ensayos.condicion WHERE nombre LIKE '%(API)%'")
        c.execute("DELETE FROM ensayos.organizacion WHERE nombre LIKE '%(API)%'")
        c.execute("DELETE FROM ensayos.tipo_intervencion WHERE codigo LIKE 'PRUEBA_API%'")


@pytest.fixture(scope="module")
def cliente():
    _limpiar()
    with TestClient(app) as c:
        yield c
    _limpiar()


def _sql(consulta: str, *params):
    with psycopg.connect(config.conninfo) as c:
        return c.execute(consulta, params).fetchone()[0]


def _estudio(patrocinador_id: int, **extra) -> dict:
    return {"nct_id": NCT, "titulo": "Estudio de prueba de la API", "resumen": "Prueba automatizada",
            "estatus_codigo": "RECRUITING", "tipo_estudio_codigo": "INTERVENTIONAL",
            "patrocinador_id": patrocinador_id, "sexo": "ALL", "participantes": 120,
            "asignacion": "RANDOMIZED", "enmascaramiento": "DOUBLE", "fecha_inicio": "2026-01-15",
            "fecha_registro": "2026-01-10", "fecha_actualizacion": "2026-02-01", **extra}


# ------------------------------------------------------------- lectura
def test_salud(cliente):
    r = cliente.get("/salud")
    assert r.status_code == 200 and r.json()["estado"] == "ok"
    assert r.json()["estudios"] == _sql("SELECT count(*) FROM ensayos.estudio")


def test_listado_paginado(cliente):
    total = _sql("SELECT count(*) FROM ensayos.estudio")
    p1 = cliente.get("/estudios", params={"limite": 5}).json()
    p2 = cliente.get("/estudios", params={"limite": 5, "desplazamiento": 5}).json()
    assert p1["total"] == total and len(p1["datos"]) == 5
    ids = [e["nct_id"] for e in p1["datos"] + p2["datos"]]
    assert ids == sorted(ids) and len(set(ids)) == 10        # orden por llave, sin traslapes


def test_filtros_y_busqueda(cliente):
    r = cliente.get("/estudios", params={"estatus_codigo": "COMPLETED", "limite": 20}).json()
    assert r["total"] == _sql("SELECT count(*) FROM ensayos.estudio WHERE estatus_codigo = 'COMPLETED'")
    assert all(e["estatus_codigo"] == "COMPLETED" for e in r["datos"])
    # sin acentos ni mayúsculas: "NUTRICION" encuentra "Nutrición"/"Nutrition"
    r = cliente.get("/organizaciones", params={"buscar": "NUTRICION"}).json()
    assert r["total"] >= 1 and all("nutricion" in o["nombre"].lower()
                                   .replace("ó", "o") for o in r["datos"])
    r = cliente.get("/estudio-sedes", params={"nct_id": "NCT04467840"}).json()
    assert r["total"] == _sql("SELECT count(*) FROM ensayos.estudio_sede WHERE nct_id = 'NCT04467840'")


def test_validacion_de_entrada(cliente):
    assert cliente.get("/estudios/XYZ").status_code == 422          # patrón ^NCT\d{8}$
    assert cliente.get("/estudios/NCT00000000").status_code == 404
    assert cliente.get("/estudios", params={"limite": 0}).status_code == 422
    assert cliente.get("/entidades/9").status_code == 422           # clave de 2 dígitos
    assert cliente.post("/condiciones", json={"nombre": "x (API)", "condicion_id": 1}).status_code == 422
    assert cliente.post("/estudio-roles-enmascarados",
                        json={"nct_id": "NCT04467840", "rol": "NADIE"}).status_code == 422


# ------------------------------------------------------------- CRUD
def test_crud_catalogo_con_llave_natural(cliente):
    alta = {"codigo": TIPO, "descripcion": "Tipo de intervención de prueba (API)"}
    r = cliente.post("/tipos-intervencion", json=alta)
    assert r.status_code == 201 and r.headers["location"] == f"/tipos-intervencion/{TIPO}"
    assert cliente.get(r.headers["location"]).json() == alta
    r = cliente.post("/tipos-intervencion", json=alta)                 # llave duplicada
    assert r.status_code == 409 and r.json()["sqlstate"] == "23505"
    r = cliente.patch(f"/tipos-intervencion/{TIPO}", json={"descripcion": "Modificada (API)"})
    assert r.status_code == 200 and r.json()["descripcion"] == "Modificada (API)"
    r = cliente.put(f"/tipos-intervencion/{TIPO}", json={"descripcion": "Reemplazada (API)"})
    assert r.status_code == 200 and r.json()["descripcion"] == "Reemplazada (API)"
    assert cliente.patch(f"/tipos-intervencion/{TIPO}", json={}).status_code == 422
    assert cliente.put(f"/tipos-intervencion/{TIPO}", json={}).status_code == 422   # PUT exige todo
    assert cliente.delete(f"/tipos-intervencion/{TIPO}").status_code == 204
    assert cliente.get(f"/tipos-intervencion/{TIPO}").status_code == 404
    assert cliente.delete(f"/tipos-intervencion/{TIPO}").status_code == 404


def test_crud_con_identidad(cliente):
    r = cliente.post("/condiciones", json={"nombre": COND})
    assert r.status_code == 201
    nuevo = r.json()["condicion_id"]
    assert isinstance(nuevo, int) and r.headers["location"] == f"/condiciones/{nuevo}"
    assert cliente.post("/condiciones", json={"nombre": COND}).status_code == 409   # UNIQUE(nombre)
    assert cliente.delete(f"/condiciones/{nuevo}").status_code == 204


def test_estudio_con_sus_listas(cliente):
    org = cliente.post("/organizaciones", json={"nombre": ORG, "clase_codigo": "OTHER"}).json()
    cond = cliente.post("/condiciones", json={"nombre": COND}).json()
    r = cliente.post("/estudios", json=_estudio(org["organizacion_id"]))
    assert r.status_code == 201, r.text

    # tablas puente y listas
    altas = [("/estudio-condiciones", {"nct_id": NCT, "condicion_id": cond["condicion_id"]}),
             ("/estudio-fases", {"nct_id": NCT, "fase_codigo": "PHASE3"}),
             ("/estudio-grupos-edad", {"nct_id": NCT, "grupo_codigo": "ADULT"}),
             ("/estudio-roles-enmascarados", {"nct_id": NCT, "rol": "PARTICIPANT"}),
             ("/identificadores-secundarios", {"nct_id": NCT, "identificador": "PROT/2026-001"}),
             ("/medidas-resultado", {"nct_id": NCT, "tipo": "PRIMARIA", "orden": 1,
                                     "descripcion": "Cambio en HbA1c, semana 24"})]
    url_doc = "https://example.org/docs/NCT99999901/Prot_000.pdf"
    altas.append(("/documentos", {"url": url_doc, "nct_id": NCT, "tipo": "Study Protocol", "etiqueta": None}))
    for ruta, cuerpo in altas:
        assert cliente.post(ruta, json=cuerpo).status_code == 201, (ruta, cliente.post(ruta, json=cuerpo).text)

    # llaves con "/" viajan codificadas en la ruta
    assert cliente.get(f"/identificadores-secundarios/{NCT}/{quote('PROT/2026-001', safe='')}").status_code == 200
    assert cliente.get(f"/documentos/{quote(url_doc, safe='')}").json()["nct_id"] == NCT
    r = cliente.patch(f"/medidas-resultado/{NCT}/PRIMARIA/1", json={"descripcion": "HbA1c, semana 26"})
    assert r.json()["descripcion"] == "HbA1c, semana 26"

    # sede en México: generalización (sede) + especialización (sede_mexico)
    mexico = cliente.get("/paises", params={"buscar": "Mexico"}).json()["datos"][0]["pais_id"]
    ciudad = cliente.get("/ciudades", params={"clave_entidad": "19", "buscar": "Monterrey"}).json()["datos"][0]
    sede = cliente.post("/sedes", json={"pais_id": mexico, "descripcion": "Hospital de prueba (API), Monterrey"}).json()
    assert cliente.post("/sedes-mexico", json={"sede_id": sede["sede_id"], "ciudad_id": ciudad["ciudad_id"],
                                               "institucion": "Hospital de prueba (API)",
                                               "codigo_postal": "64460"}).status_code == 201
    assert cliente.post("/estudio-sedes", json={"nct_id": NCT, "sede_id": sede["sede_id"]}).status_code == 201

    # el detalle reconstruye el registro con todas sus listas
    d = cliente.get(f"/estudios/{NCT}/detalle").json()
    assert d["patrocinador"]["nombre"] == ORG and d["condiciones"] == [COND] and d["fases"] == ["PHASE3"]
    assert d["sedes"][0]["entidad"] == "Nuevo León" and d["identificadores_secundarios"] == ["PROT/2026-001"]

    # baja del estudio: ON DELETE CASCADE limpia sus listas, no los catálogos ni la sede
    assert cliente.delete(f"/estudios/{NCT}").status_code == 204
    assert cliente.get("/estudio-fases", params={"nct_id": NCT}).json()["total"] == 0
    assert cliente.get(f"/sedes/{sede['sede_id']}").status_code == 200
    assert cliente.delete(f"/sedes/{sede['sede_id']}").status_code == 204          # cascada a sede_mexico
    assert cliente.get(f"/sedes-mexico/{sede['sede_id']}").status_code == 404
    for ruta in (f"/condiciones/{cond['condicion_id']}", f"/organizaciones/{org['organizacion_id']}"):
        assert cliente.delete(ruta).status_code == 204


def test_restricciones_de_la_base(cliente):
    org = cliente.post("/organizaciones", json={"nombre": ORG + " 2", "clase_codigo": "OTHER"}).json()
    # CHECK entre columnas: lo valida PostgreSQL, la API responde 422 con el nombre de la restricción
    r = cliente.post("/estudios", json=_estudio(org["organizacion_id"], fecha_fin="2025-01-01"))
    assert r.status_code == 422 and r.json()["restriccion"] == "ck_estudio_fin_vs_inicio"
    # llave foránea inexistente
    r = cliente.post("/estudios", json=_estudio(999_999_999))
    assert r.status_code == 409 and r.json()["sqlstate"] == "23503"
    # no se puede borrar un padre referenciado
    r = cliente.delete("/fases/PHASE3")
    assert r.status_code == 409 and "estudio_fase" in r.json()["detail"]
    # NOT NULL y dominio en un PATCH
    assert cliente.post("/estudios", json=_estudio(org["organizacion_id"])).status_code == 201
    assert cliente.patch(f"/estudios/{NCT}", json={"titulo": None}).status_code == 422
    assert cliente.patch(f"/estudios/{NCT}", json={"participantes": -1}).status_code == 422
    assert cliente.patch(f"/estudios/{NCT}", json={"fecha_resultados": "2020-01-01"}).status_code == 422
    assert cliente.delete(f"/estudios/{NCT}").status_code == 204
    assert cliente.delete(f"/organizaciones/{org['organizacion_id']}").status_code == 204


def test_auditoria_registra_los_cambios(cliente):
    r = cliente.post("/condiciones", json={"nombre": COND + " auditada"})
    nuevo = r.json()["condicion_id"]
    cliente.patch(f"/condiciones/{nuevo}", json={"nombre": COND + " auditada y corregida"})
    cliente.delete(f"/condiciones/{nuevo}")
    bit = cliente.get("/auditoria/bitacora", params={"tabla": "condicion", "limite": 3}).json()
    assert [m["operacion"] for m in bit] == ["DELETE", "UPDATE", "INSERT"]
    assert bit[1]["estado_previo"]["nombre"] == COND + " auditada"
    assert bit[1]["estado_nuevo"]["nombre"] == COND + " auditada y corregida"
    assert {m["aplicacion"] for m in bit} == {"api-ensayos-mx"}
    assert len({m["transaccion"] for m in bit}) == 3                 # una transacción por petición


# ------------------------------------------------------------- análisis
def test_analisis(cliente):
    ent = cliente.get("/analisis/entidades", params={"orden": "clave"}).json()
    assert len(ent) == 33 and ent[0]["clave"] == "00"
    assert cliente.post("/analisis/entidades/refrescar").status_code == 200
    r = cliente.get("/analisis/estudios", params={"sector": "Industria", "limite": 5}).json()
    assert r["total"] > 0 and all(e["sector"] == "Industria" for e in r["datos"])


def test_documentacion_openapi(cliente):
    esquema = cliente.get("/openapi.json").json()
    operaciones = sum(len(v) for v in esquema["paths"].values())
    assert operaciones == 17 * 6 + 8 * 4 + 6     # 17 tablas con PUT/PATCH, 8 puente, 6 consultas
