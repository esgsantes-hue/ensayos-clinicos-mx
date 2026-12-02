"""
Especificación de las 25 tablas del esquema normalizado (schema `ensayos`).

Cada `Tabla` replica el DDL de sql/04_normalizacion/03_ddl_esquema_normalizado.sql:
columnas, tipos, NULL/NOT NULL, columnas de identidad, llave primaria y
dominios (CHECK). A partir de esta especificación `crud.py` genera, para
cada tabla, los modelos de Pydantic y las rutas REST (CRUD).

La base de datos sigue siendo la autoridad: las validaciones de aquí solo
adelantan errores obvios (tipo, longitud, patrón, dominio). Las reglas entre
columnas (p. ej. fecha_fin >= fecha_inicio), la unicidad y las llaves
foráneas las hace cumplir PostgreSQL y la API traduce sus errores a
códigos HTTP (ver main.py).
"""
from __future__ import annotations

import datetime as dt
from dataclasses import dataclass, field
from typing import Any, Literal

# Dominios repetidos (iguales a los CHECK del DDL)
NCT = {"pattern": r"^NCT\d{8}$", "ejemplo": "NCT04467840"}
SEXO = Literal["ALL", "FEMALE", "MALE"]
ASIGNACION = Literal["RANDOMIZED", "NON_RANDOMIZED", "NA"]
MODELO_INTERVENCION = Literal["SINGLE_GROUP", "PARALLEL", "CROSSOVER", "FACTORIAL", "SEQUENTIAL"]
ENMASCARAMIENTO = Literal["NONE", "SINGLE", "DOUBLE", "TRIPLE", "QUADRUPLE"]
PROPOSITO = Literal["TREATMENT", "PREVENTION", "DIAGNOSTIC", "ECT", "SUPPORTIVE_CARE", "SCREENING",
                    "HEALTH_SERVICES_RESEARCH", "BASIC_SCIENCE", "DEVICE_FEASIBILITY", "OTHER"]
MODELO_OBSERVACIONAL = Literal["COHORT", "CASE_CONTROL", "CASE_ONLY", "CASE_CROSSOVER",
                               "ECOLOGIC_OR_COMMUNITY", "FAMILY_BASED", "DEFINED_POPULATION",
                               "NATURAL_HISTORY", "OTHER"]
PERSPECTIVA = Literal["RETROSPECTIVE", "PROSPECTIVE", "CROSS_SECTIONAL", "OTHER"]
ROL_ENMASCARADO = Literal["PARTICIPANT", "CARE_PROVIDER", "INVESTIGATOR", "OUTCOMES_ASSESSOR"]
TIPO_MEDIDA = Literal["PRIMARIA", "SECUNDARIA", "OTRA"]


@dataclass(frozen=True)
class Col:
    nombre: str
    tipo: Any                       # str, int, bool, dt.date o Literal[...]
    nulo: bool = False              # admite NULL (opcional en el alta)
    identidad: bool = False         # GENERATED ALWAYS AS IDENTITY: la asigna PostgreSQL
    restr: dict = field(default_factory=dict)   # max_length, pattern, ge, gt
    ejemplo: Any = None


def col(nombre: str, tipo: Any = str, *, nulo: bool = False, identidad: bool = False,
        ejemplo: Any = None, **restr) -> Col:
    ejemplo = restr.pop("ejemplo", ejemplo)
    return Col(nombre, tipo, nulo, identidad, restr, ejemplo)


@dataclass(frozen=True)
class Tabla:
    nombre: str                     # tabla en el esquema ensayos
    ruta: str                       # prefijo REST
    etiqueta: str                   # grupo en la documentación /docs
    descripcion: str
    columnas: list[Col]
    pk: list[str]
    filtros: list[str] = field(default_factory=list)   # filtros de igualdad en el listado
    buscar: str | None = None       # columna de texto para ?buscar= (sin acentos ni mayúsculas)

    def columna(self, nombre: str) -> Col:
        return next(c for c in self.columnas if c.nombre == nombre)

    @property
    def insertables(self) -> list[Col]:
        return [c for c in self.columnas if not c.identidad]

    @property
    def modificables(self) -> list[Col]:
        return [c for c in self.columnas if c.nombre not in self.pk and not c.identidad]


CAT, GEO, EST, LIS, SED = ("Catálogos", "Geografía", "Estudios y organizaciones",
                           "Listas del estudio (4NF)", "Sedes")

TABLAS: list[Tabla] = [
    # ------------------------------------------------------------ catálogos
    Tabla("estatus_estudio", "/estatus-estudio", CAT, "Estado general del estudio (Overall Status).",
          [col("codigo", max_length=30, ejemplo="COMPLETED"), col("descripcion", min_length=1),
           col("es_activo", bool)], pk=["codigo"]),
    Tabla("tipo_estudio", "/tipos-estudio", CAT, "Intervencional, observacional o acceso ampliado.",
          [col("codigo", max_length=20, ejemplo="INTERVENTIONAL"), col("descripcion", min_length=1)],
          pk=["codigo"]),
    Tabla("clase_organizacion", "/clases-organizacion", CAT, "Clase de organización (Funder Type).",
          [col("codigo", max_length=12, ejemplo="INDUSTRY"), col("descripcion", min_length=1)], pk=["codigo"]),
    Tabla("fase", "/fases", CAT, "Fase clínica.",
          [col("codigo", max_length=15, ejemplo="PHASE3"), col("descripcion", min_length=1),
           col("orden", int, ge=0, le=32767)], pk=["codigo"]),
    Tabla("grupo_edad", "/grupos-edad", CAT, "Grupos de edad estándar de ClinicalTrials.gov.",
          [col("codigo", max_length=12, ejemplo="ADULT"), col("descripcion", min_length=1),
           col("edad_minima", int, ge=0, le=32767), col("edad_maxima", int, nulo=True, ge=0, le=32767)],
          pk=["codigo"]),
    Tabla("tipo_intervencion", "/tipos-intervencion", CAT, "Tipo de intervención (fármaco, dispositivo, ...).",
          [col("codigo", max_length=25, ejemplo="DRUG"), col("descripcion", min_length=1)], pk=["codigo"]),
    # ------------------------------------------------------------ geografía
    Tabla("pais", "/paises", GEO, "Países de las sedes.",
          [col("pais_id", int, identidad=True), col("nombre", min_length=1, ejemplo="Mexico")],
          pk=["pais_id"], buscar="nombre"),
    Tabla("entidad_federativa", "/entidades", GEO, "Entidades federativas (clave INEGI; 00 = no especificada).",
          [col("clave", pattern=r"^\d{2}$", ejemplo="09"), col("nombre", min_length=1),
           col("abreviatura", max_length=5), col("poblacion_2020", int, nulo=True, gt=0)],
          pk=["clave"], buscar="nombre"),
    Tabla("ciudad", "/ciudades", GEO, "Ciudades de México, identificadas por (entidad, nombre).",
          [col("ciudad_id", int, identidad=True), col("clave_entidad", pattern=r"^\d{2}$", ejemplo="19"),
           col("nombre", min_length=1, ejemplo="Monterrey")],
          pk=["ciudad_id"], filtros=["clave_entidad"], buscar="nombre"),
    # ------------------------------------------------- estudios y organizaciones
    Tabla("organizacion", "/organizaciones", EST, "Patrocinadores y colaboradores.",
          [col("organizacion_id", int, identidad=True), col("nombre", min_length=1),
           col("clase_codigo", nulo=True, max_length=12, ejemplo="INDUSTRY")],
          pk=["organizacion_id"], filtros=["clase_codigo"], buscar="nombre"),
    Tabla("estudio", "/estudios", EST, "Estudio registrado en ClinicalTrials.gov con al menos una sede en México.",
          [col("nct_id", **NCT), col("titulo", min_length=1), col("acronimo", nulo=True),
           col("resumen", min_length=1), col("estatus_codigo", max_length=30, ejemplo="RECRUITING"),
           col("tipo_estudio_codigo", max_length=20, ejemplo="INTERVENTIONAL"),
           col("patrocinador_id", int), col("sexo", SEXO),
           col("participantes", int, nulo=True, ge=0),
           col("asignacion", ASIGNACION, nulo=True),
           col("modelo_intervencion", MODELO_INTERVENCION, nulo=True),
           col("enmascaramiento", ENMASCARAMIENTO, nulo=True),
           col("proposito_principal", PROPOSITO, nulo=True),
           col("modelo_observacional", MODELO_OBSERVACIONAL, nulo=True),
           col("perspectiva_temporal", PERSPECTIVA, nulo=True),
           col("fecha_inicio", dt.date, nulo=True), col("fecha_fin_primaria", dt.date, nulo=True),
           col("fecha_fin", dt.date, nulo=True), col("fecha_registro", dt.date),
           col("fecha_resultados", dt.date, nulo=True), col("fecha_actualizacion", dt.date)],
          pk=["nct_id"], filtros=["estatus_codigo", "tipo_estudio_codigo", "patrocinador_id", "sexo"],
          buscar="titulo"),
    # ------------------------------------------- listas del estudio (cortes de Fagin)
    Tabla("condicion", "/condiciones", LIS, "Enfermedad o condición estudiada (grafías unificadas).",
          [col("condicion_id", int, identidad=True), col("nombre", min_length=1, ejemplo="Type 2 Diabetes")],
          pk=["condicion_id"], buscar="nombre"),
    Tabla("estudio_condicion", "/estudio-condiciones", LIS, "Relación estudio ↠ condición.",
          [col("nct_id", **NCT), col("condicion_id", int)],
          pk=["nct_id", "condicion_id"], filtros=["nct_id", "condicion_id"]),
    Tabla("intervencion", "/intervenciones", LIS, "Intervención evaluada: el par (tipo, nombre).",
          [col("intervencion_id", int, identidad=True), col("tipo_codigo", max_length=25, ejemplo="DRUG"),
           col("nombre", min_length=1)],
          pk=["intervencion_id"], filtros=["tipo_codigo"], buscar="nombre"),
    Tabla("estudio_intervencion", "/estudio-intervenciones", LIS, "Relación estudio ↠ intervención.",
          [col("nct_id", **NCT), col("intervencion_id", int)],
          pk=["nct_id", "intervencion_id"], filtros=["nct_id", "intervencion_id"]),
    Tabla("estudio_colaborador", "/estudio-colaboradores", LIS, "Relación estudio ↠ organización colaboradora.",
          [col("nct_id", **NCT), col("organizacion_id", int)],
          pk=["nct_id", "organizacion_id"], filtros=["nct_id", "organizacion_id"]),
    Tabla("estudio_fase", "/estudio-fases", LIS, "Relación estudio ↠ fase.",
          [col("nct_id", **NCT), col("fase_codigo", max_length=15, ejemplo="PHASE3")],
          pk=["nct_id", "fase_codigo"], filtros=["nct_id", "fase_codigo"]),
    Tabla("estudio_grupo_edad", "/estudio-grupos-edad", LIS, "Relación estudio ↠ grupo de edad.",
          [col("nct_id", **NCT), col("grupo_codigo", max_length=12, ejemplo="ADULT")],
          pk=["nct_id", "grupo_codigo"], filtros=["nct_id", "grupo_codigo"]),
    Tabla("estudio_rol_enmascarado", "/estudio-roles-enmascarados", LIS, "Quién está cegado en el estudio.",
          [col("nct_id", **NCT), col("rol", ROL_ENMASCARADO)],
          pk=["nct_id", "rol"], filtros=["nct_id", "rol"]),
    Tabla("identificador_secundario", "/identificadores-secundarios", LIS,
          "Otros identificadores (protocolo del patrocinador, EudraCT, ...). "
          "Si el identificador trae '/', codifíquelo como %2F en la ruta.",
          [col("nct_id", **NCT), col("identificador", min_length=1)],
          pk=["nct_id", "identificador"], filtros=["nct_id"], buscar="identificador"),
    Tabla("medida_resultado", "/medidas-resultado", LIS, "Medidas de resultado primarias, secundarias y otras.",
          [col("nct_id", **NCT), col("tipo", TIPO_MEDIDA), col("orden", int, gt=0, le=32767),
           col("descripcion", min_length=1)],
          pk=["nct_id", "tipo", "orden"], filtros=["nct_id", "tipo"], buscar="descripcion"),
    Tabla("documento", "/documentos", LIS,
          "Protocolos, planes de análisis y consentimientos. La llave es la URL: "
          "en la ruta debe ir codificada (https%3A%2F%2F...).",
          [col("url", min_length=1, ejemplo="https://cdn.clinicaltrials.gov/large-docs/40/NCT04467840/Prot_000.pdf"),
           col("nct_id", **NCT), col("tipo", min_length=1, ejemplo="Study Protocol"), col("etiqueta", nulo=True)],
          pk=["url"], filtros=["nct_id", "tipo"]),
    # ------------------------------------------------------------ sedes
    Tabla("sede", "/sedes", SED, "Sede de un estudio en cualquier país (generalización).",
          [col("sede_id", int, identidad=True), col("pais_id", int), col("descripcion", min_length=1)],
          pk=["sede_id"], filtros=["pais_id"], buscar="descripcion"),
    Tabla("sede_mexico", "/sedes-mexico", SED,
          "Especialización de sede para México (institución, ciudad y CP estandarizados). "
          "Su llave es la misma sede_id de /sedes (relación 1 a 0..1).",
          [col("sede_id", int), col("ciudad_id", int), col("institucion", nulo=True),
           col("codigo_postal", nulo=True, pattern=r"^\d{5}$", ejemplo="06720")],
          pk=["sede_id"], filtros=["ciudad_id", "codigo_postal"], buscar="institucion"),
    Tabla("estudio_sede", "/estudio-sedes", SED, "Relación estudio ↠ sede.",
          [col("nct_id", **NCT), col("sede_id", int)],
          pk=["nct_id", "sede_id"], filtros=["nct_id", "sede_id"]),
]

assert len(TABLAS) == 25, "el esquema normalizado tiene 25 tablas"
