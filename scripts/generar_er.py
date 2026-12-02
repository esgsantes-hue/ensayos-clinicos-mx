#!/usr/bin/env python3
"""
Genera el diagrama entidad-relación del esquema normalizado leyendo el
catálogo de PostgreSQL (information_schema / pg_catalog), de modo que el
diagrama siempre coincide con el DDL real.

Salidas:
    docs/er/diagrama_er.dot      (Graphviz)  -> .png y .svg si existe `dot`
    docs/er/diagrama_er.mmd      (Mermaid erDiagram)
    docs/er/diagrama_er_compacto.*  (solo tablas y llaves; vista general horizontal)
    docs/diccionario_datos.md    (diccionario del esquema: COMMENT ON, tipos,
                                  llaves, CHECK y renglones por tabla)

Uso:  python scripts/generar_er.py
"""
from __future__ import annotations

import os
import shutil
import subprocess
from collections import defaultdict
from pathlib import Path

import psycopg

RAIZ = Path(__file__).resolve().parents[1]
SALIDA = RAIZ / "docs" / "er"
SALIDA.mkdir(parents=True, exist_ok=True)

GRUPOS = {
    "Catálogos de dominio": ["estatus_estudio", "tipo_estudio", "clase_organizacion", "fase",
                             "grupo_edad", "tipo_intervencion"],
    "Estudio y organizaciones": ["estudio", "organizacion"],
    "Listas del estudio (cortes de Fagin)": ["condicion", "estudio_condicion", "intervencion",
                                             "estudio_intervencion", "estudio_colaborador",
                                             "estudio_fase", "estudio_grupo_edad",
                                             "estudio_rol_enmascarado", "identificador_secundario",
                                             "medida_resultado", "documento"],
    "Sedes y geografía": ["sede", "sede_mexico", "estudio_sede", "pais", "entidad_federativa", "ciudad"],
}
COLOR_GRUPO = {
    "Catálogos de dominio": "#f3f3f3",
    "Estudio y organizaciones": "#e3effc",
    "Listas del estudio (cortes de Fagin)": "#fdeee6",
    "Sedes y geografía": "#e3f7f2",
}


def conectar():
    return psycopg.connect(host=os.getenv("PGHOST", "localhost"), port=os.getenv("PGPORT", "5423"),
                           user=os.getenv("PGUSER", "postgres"), password=os.getenv("PGPASSWORD", "password"),
                           dbname=os.getenv("PGDATABASE", "ensayos_mx"))


def leer_catalogo(con):
    with con.cursor() as cur:
        cur.execute("""
            SELECT table_name, column_name, data_type, is_nullable, ordinal_position,
                   character_maximum_length
              FROM information_schema.columns
             WHERE table_schema = 'ensayos'
             ORDER BY table_name, ordinal_position""")
        columnas = defaultdict(list)
        for t, c, tipo, nul, _, largo in cur.fetchall():
            tipo_corto = {"character varying": "varchar", "character": "char", "integer": "int",
                          "smallint": "smallint", "boolean": "bool", "text": "text", "date": "date",
                          "bigint": "bigint"}.get(tipo, tipo)
            if largo and tipo_corto in ("varchar", "char"):
                tipo_corto += f"({largo})"
            columnas[t].append((c, tipo_corto, nul == "YES"))
        cur.execute("""
            SELECT tc.table_name, kcu.column_name, tc.constraint_type
              FROM information_schema.table_constraints tc
              JOIN information_schema.key_column_usage kcu
                ON kcu.constraint_name = tc.constraint_name AND kcu.table_schema = tc.table_schema
             WHERE tc.table_schema = 'ensayos' AND tc.constraint_type IN ('PRIMARY KEY', 'UNIQUE', 'FOREIGN KEY')""")
        marcas = defaultdict(set)
        for t, c, tipo in cur.fetchall():
            marcas[(t, c)].add({"PRIMARY KEY": "PK", "UNIQUE": "UK", "FOREIGN KEY": "FK"}[tipo])
        cur.execute("""
            SELECT con.conname, cl.relname AS hija, pa.relname AS padre,
                   array_agg(att.attname ORDER BY u.ord) AS cols_hija
              FROM pg_constraint con
              JOIN pg_class cl ON cl.oid = con.conrelid
              JOIN pg_class pa ON pa.oid = con.confrelid
              JOIN pg_namespace n ON n.oid = cl.relnamespace
              CROSS JOIN LATERAL unnest(con.conkey) WITH ORDINALITY AS u (attnum, ord)
              JOIN pg_attribute att ON att.attrelid = cl.oid AND att.attnum = u.attnum
             WHERE con.contype = 'f' AND n.nspname = 'ensayos'
             GROUP BY con.conname, cl.relname, pa.relname
             ORDER BY hija, padre""")
        fks = cur.fetchall()
    return columnas, marcas, fks


def dot(columnas, marcas, fks) -> str:
    l = ['digraph ER {', '  graph [rankdir=LR, splines=true, nodesep=0.35, ranksep=0.9, fontname="DejaVu Sans",',
         '         label="Esquema normalizado (4NF) · ensayos_mx · generado desde el catálogo de PostgreSQL",',
         '         labelloc=t, fontsize=16, pad=0.3];',
         '  node [shape=plaintext, fontname="DejaVu Sans", fontsize=10];',
         '  edge [color="#666666", arrowsize=0.8, dir=both, arrowtail=crow, arrowhead=tee];']
    for i, (grupo, tablas) in enumerate(GRUPOS.items()):
        l.append(f'  subgraph cluster_{i} {{ label="{grupo}"; style="rounded,filled"; color="#cccccc"; '
                 f'fillcolor="{COLOR_GRUPO[grupo]}"; fontsize=12;')
        for t in tablas:
            filas = [f'<tr><td bgcolor="#191919" colspan="2"><font color="white"><b>{t}</b></font></td></tr>']
            for c, tipo, nulo in columnas[t]:
                m = "·".join(sorted(marcas.get((t, c), set())))
                nombre = f"<b>{c}</b>" if "PK" in m else c
                if nulo:
                    nombre = f"<i>{nombre}</i>"
                filas.append(f'<tr><td align="left" port="{c}">{nombre}</td>'
                             f'<td align="left"><font color="#666666">{tipo}{(" " + m) if m else ""}</font></td></tr>')
            l.append(f'    {t} [label=<<table border="0" cellborder="1" cellspacing="0" cellpadding="3" '
                     f'bgcolor="white">{"".join(filas)}</table>>];')
        l.append('  }')
    for _, hija, padre, cols in fks:
        pk_hija = {c for c, _, _ in columnas[hija] if "PK" in marcas.get((hija, c), set())}
        # FK que es toda la PK de la hija (sede_mexico.sede_id): relación 1 a 0..1
        extra = ', arrowtail=teeodot' if set(cols) == pk_hija else ''
        l.append(f'  {hija} -> {padre} [tooltip="{hija}({", ".join(cols)}) → {padre}"{extra}];')
    l.append('}')
    return "\n".join(l)


COLOR_COMPACTO = {  # (relleno, borde) por grupo
    "Catálogos de dominio": ("#f1f1ef", "#8a8f98"),
    "Estudio y organizaciones": ("#dcebfb", "#257de0"),
    "Listas del estudio (cortes de Fagin)": ("#fde8dc", "#f47230"),
    "Sedes y geografía": ("#e3f1ea", "#3a8f6a"),
}


def dot_compacto(columnas, marcas, fks) -> str:
    """Vista general: una caja por tabla con su llave primaria, coloreada por grupo."""
    grupo_de = {t: g for g, ts in GRUPOS.items() for t in ts}
    l = ['digraph ER {',
         '  graph [rankdir=RL, nodesep=0.18, ranksep=0.55, pad=0.15, fontname="DejaVu Sans", splines=true];',
         '  node [shape=box, style="rounded,filled", fontname="DejaVu Sans", fontsize=15, margin="0.14,0.06", penwidth=2];',
         '  edge [color="#7d8590", arrowsize=0.7, dir=both, arrowtail=crow, arrowhead=tee, penwidth=1.4];']
    for t in columnas:
        relleno, borde = COLOR_COMPACTO[grupo_de[t]]
        pk = ", ".join(c for c, _, _ in columnas[t] if "PK" in marcas.get((t, c), set()))
        l.append(f'  {t} [label=<<b>{t}</b><br/><font point-size="11" color="#555555">{pk}</font>>, '
                 f'fillcolor="{relleno}", color="{borde}"];')
    for _, hija, padre, cols in fks:
        l.append(f'  {hija} -> {padre};')
    l.append('}')
    return "\n".join(l)


def mermaid(columnas, marcas, fks) -> str:
    l = ["erDiagram"]
    for _, hija, padre, cols in fks:
        # cardinalidad: si la FK es toda la PK de la hija (sede_mexico) es 1 a 0..1
        pk_hija = {c for c, _, _ in columnas[hija] if "PK" in marcas.get((hija, c), set())}
        nulas = {c for c, _, nulo in columnas[hija] if nulo}
        padre_lado = "|o" if set(cols) & nulas else "||"      # FK que admite NULL: 0..1 del lado padre
        rel = padre_lado + ("--o|" if set(cols) == pk_hija else "--o{")
        etiqueta = ", ".join(cols)
        l.append(f'    {padre} {rel} {hija} : "{etiqueta}"')
    for t, cols in columnas.items():
        l.append(f"    {t} {{")
        for c, tipo, _ in cols:
            m = sorted(marcas.get((t, c), set()))
            tipo_m = tipo.replace("(", "_").replace(")", "")
            l.append(f"        {tipo_m} {c}{(' ' + ','.join(m)) if m else ''}")
        l.append("    }")
    return "\n".join(l) + "\n"


def diccionario(con, columnas, marcas, fks) -> str:
    destino = {(hija, c): padre for _, hija, padre, cols in fks for c in cols}
    with con.cursor() as cur:
        cur.execute("""SELECT c.relname, obj_description(c.oid, 'pg_class'),
                              (xpath('/row/n/text()', query_to_xml(format('SELECT count(*) AS n FROM ensayos.%I',
                                     c.relname), false, true, '')))[1]::text::bigint
                         FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                        WHERE n.nspname = 'ensayos' AND c.relkind = 'r'""")
        info = {t: (com or "", filas) for t, com, filas in cur.fetchall()}
        cur.execute("""SELECT cl.relname, a.attname, col_description(cl.oid, a.attnum)
                         FROM pg_attribute a
                         JOIN pg_class cl ON cl.oid = a.attrelid
                         JOIN pg_namespace n ON n.oid = cl.relnamespace
                        WHERE n.nspname = 'ensayos' AND cl.relkind = 'r' AND a.attnum > 0 AND NOT a.attisdropped""")
        comentario = {(t, c): com or "" for t, c, com in cur.fetchall()}
        cur.execute("""SELECT cl.relname, con.conname, pg_get_constraintdef(con.oid)
                         FROM pg_constraint con JOIN pg_class cl ON cl.oid = con.conrelid
                         JOIN pg_namespace n ON n.oid = cl.relnamespace
                        WHERE n.nspname = 'ensayos' AND con.contype IN ('c', 'u')
                        ORDER BY cl.relname, con.conname""")
        restricciones = defaultdict(list)
        for t, nombre, definicion in cur.fetchall():
            restricciones[t].append(f"`{nombre}`: `{definicion}`")
    l = ["# Diccionario de datos del esquema normalizado (`ensayos`)", "",
         "Generado por `scripts/generar_er.py` a partir del catálogo de PostgreSQL (`COMMENT ON`, tipos, llaves",
         "y restricciones de `sql/04_normalizacion/03_ddl_esquema_normalizado.sql`). El diccionario del CSV",
         "original está en la sección 1 del README.", "",
         f"25 tablas · {sum(f for _, f in info.values()):,} renglones.", ""]
    for grupo, tablas in GRUPOS.items():
        l += [f"## {grupo}", ""]
        for t in tablas:
            com, filas = info[t]
            l += [f"### `{t}`", "", f"{com}. **{filas:,} renglones.**", "",
                  "| Columna | Tipo | Nulo | Llave | Descripción |", "| --- | --- | --- | --- | --- |"]
            for c, tipo, nulo in columnas[t]:
                m = sorted(marcas.get((t, c), set()))
                llave = ", ".join(m)
                if (t, c) in destino:
                    llave += f" → `{destino[(t, c)]}`"
                l.append(f"| `{c}` | {tipo} | {'sí' if nulo else 'no'} | {llave} | {comentario.get((t, c), '')} |")
            if restricciones[t]:
                l += ["", "Restricciones: " + " · ".join(restricciones[t])]
            l.append("")
    return "\n".join(l).replace(" | " + chr(10), " |" + chr(10))


def main():
    con = conectar()
    columnas, marcas, fks = leer_catalogo(con)
    (RAIZ / "docs" / "diccionario_datos.md").write_text(diccionario(con, columnas, marcas, fks), encoding="utf-8")
    con.close()
    (SALIDA / "diagrama_er.dot").write_text(dot(columnas, marcas, fks), encoding="utf-8")
    (SALIDA / "diagrama_er.mmd").write_text(mermaid(columnas, marcas, fks), encoding="utf-8")
    (SALIDA / "diagrama_er_compacto.dot").write_text(dot_compacto(columnas, marcas, fks), encoding="utf-8")
    if shutil.which("dot"):
        for nombre in ("diagrama_er", "diagrama_er_compacto"):
            for fmt, dpi in (("png", "200" if nombre.endswith("compacto") else "130"), ("svg", "72")):
                subprocess.run(["dot", f"-T{fmt}", f"-Gdpi={dpi}", str(SALIDA / f"{nombre}.dot"),
                                "-o", str(SALIDA / f"{nombre}.{fmt}")], check=True)
    print(f"{len(columnas)} tablas, {len(fks)} llaves foráneas -> {SALIDA}")


if __name__ == "__main__":
    main()
