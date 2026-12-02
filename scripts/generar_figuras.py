#!/usr/bin/env python3
"""
Genera las figuras del README (docs/figuras/*.png) y tablas en Markdown
(docs/resultados/tablas_readme.md) a partir de las MISMAS consultas SQL del
análisis (sql/06_analisis/*.sql). Python solo ejecuta las consultas y dibuja;
todo el cálculo vive en SQL.

Uso (con la base ya reconstruida por scripts/reconstruir_todo.sh):
    pip install -r scripts/requirements-figuras.txt
    python scripts/generar_figuras.py

Conexión: variables PGHOST, PGPORT, PGUSER, PGPASSWORD (por defecto las del
entorno labs-setup del curso: localhost:5423, postgres/password).
"""
from __future__ import annotations

import os
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import pandas as pd  # noqa: E402
import psycopg  # noqa: E402

RAIZ = Path(__file__).resolve().parents[1]
SQL = RAIZ / "sql" / "06_analisis"
FIG = RAIZ / "docs" / "figuras"
RES = RAIZ / "docs" / "resultados"
FIG.mkdir(parents=True, exist_ok=True)

# Paleta categórica validada (orden fijo) y tintas de texto.
AZUL, NARANJA, AQUA = "#257de0", "#f47230", "#00b894"
TEXTO, TEXTO2, REJILLA, GRIS = "#191919", "#666666", "#e6e6e6", "#b3b3b3"
RAMPA = ["#84b9f3", "#338ced", "#1b64be", "#0e3d7e"]  # ordinal (claro -> oscuro)
FUENTE = "Fuente: ClinicalTrials.gov (NLM/NIH), estudios con sede en México; corte 2026-12-01."

plt.rcParams.update({
    "font.family": "DejaVu Sans", "font.size": 10, "axes.edgecolor": GRIS,
    "axes.labelcolor": TEXTO2, "xtick.color": TEXTO2, "ytick.color": TEXTO2,
    "axes.spines.top": False, "axes.spines.right": False, "axes.grid": True,
    "grid.color": REJILLA, "grid.linewidth": 0.8, "axes.axisbelow": True,
    "figure.dpi": 110, "savefig.dpi": 160, "savefig.bbox": "tight",
})


def conectar() -> psycopg.Connection:
    return psycopg.connect(
        host=os.getenv("PGHOST", "localhost"), port=os.getenv("PGPORT", "5423"),
        user=os.getenv("PGUSER", "postgres"), password=os.getenv("PGPASSWORD", "password"),
        dbname=os.getenv("PGDATABASE", "ensayos_mx"),
    )


def resultados(con: psycopg.Connection, archivo: str) -> list[pd.DataFrame]:
    """Ejecuta un archivo .sql completo y devuelve un DataFrame por SELECT."""
    texto = (SQL / archivo).read_text(encoding="utf-8")
    dfs: list[pd.DataFrame] = []
    with con.cursor() as cur:
        cur.execute(texto)
        while True:
            if cur.description is not None:
                cols = [d.name for d in cur.description]
                dfs.append(pd.DataFrame(cur.fetchall(), columns=cols))
            if not cur.nextset():
                break
    return dfs


def titulo(ax, t: str, sub: str | None = None) -> None:
    """Título a la izquierda y subtítulo debajo, separados en puntos (no en
    fracciones del eje) para que no se encimen en figuras altas."""
    ax.set_title(t, loc="left", fontsize=13, color=TEXTO, fontweight="bold", pad=24 if sub else 8)
    if sub:
        ax.annotate(sub, xy=(0, 1), xycoords="axes fraction", xytext=(0, 7),
                    textcoords="offset points", fontsize=9.5, color=TEXTO2, va="bottom")


def pie(fig, texto: str = FUENTE) -> None:
    """Fuente al pie, ~0.45 pulgadas debajo del borde de la figura (no se
    encima con la etiqueta del eje x, sin importar la altura de la figura)."""
    fig.text(0.01, -0.45 / fig.get_figheight(), texto, fontsize=8, color=TEXTO2, ha="left")


def tabla_md(df: pd.DataFrame, max_filas: int | None = None) -> str:
    d = df if max_filas is None else df.head(max_filas)
    cab = "| " + " | ".join(str(c) for c in d.columns) + " |"
    sep = "| " + " | ".join("---" for _ in d.columns) + " |"
    filas = ["| " + " | ".join("" if pd.isna(v) else str(v) for v in r) + " |" for r in d.itertuples(index=False)]
    return "\n".join([cab, sep, *filas])


def main() -> None:
    con = conectar()
    md: list[str] = ["# Tablas generadas para el README\n",
                     "Generadas por `scripts/generar_figuras.py` desde `sql/06_analisis/`.\n"]

    # ---------------- A1 · Tendencia anual ----------------
    (a1,) = resultados(con, "01_tendencia_anual.sql")
    a1 = a1[a1.anio <= 2025].astype({"anio": int})
    fig, (ax, ax2) = plt.subplots(2, 1, figsize=(10, 6.4), height_ratios=[3, 1.3], sharex=True)
    ax.bar(a1.anio, a1.industria, color=AZUL, width=0.78, label="Industria", edgecolor="white", linewidth=1)
    ax.bar(a1.anio, a1.no_industria, bottom=a1.industria, color=NARANJA, width=0.78,
           label="No industria (academia, hospitales, gobierno)", edgecolor="white", linewidth=1)
    ax.set_ylabel("Estudios que inician")
    ax.legend(frameon=False, loc="upper left")
    titulo(ax, "Estudios clínicos con sede en México por año de inicio",
           "Barras apiladas por sector del patrocinador principal, 2000-2025")
    ax2.plot(a1.anio, a1.pct_industria.astype(float), color=AZUL, linewidth=2, marker="o", markersize=4)
    ax2.set_ylabel("% industria")
    ax2.set_ylim(40, 95)
    for anio in (2004, 2020):
        v = float(a1.loc[a1.anio == anio, "pct_industria"].iloc[0])
        ax2.annotate(f"{v:.0f} %", (anio, v), textcoords="offset points", xytext=(0, 7),
                     ha="center", fontsize=9, color=TEXTO)
    pie(fig)
    fig.savefig(FIG / "fig01_tendencia_anual.png")
    plt.close(fig)
    md += ["## A1 · Tendencia anual\n", tabla_md(a1), ""]

    # ---------------- A2 · Áreas terapéuticas ----------------
    (a2,) = resultados(con, "02_areas_terapeuticas.sql")
    piv = a2.pivot_table(index="area", columns="periodo", values="pct_periodo", aggfunc="first").fillna(0)
    piv = piv.sort_values("2020-2026", ascending=True).tail(10)
    fig, ax = plt.subplots(figsize=(10, 6))
    y = range(len(piv))
    alto = 0.26
    for k, (per, color) in enumerate(zip(["2000-2009", "2010-2019", "2020-2026"], RAMPA[:1] + RAMPA[1:3])):
        ax.barh([i + (k - 1) * alto for i in y], piv[per].astype(float), height=alto * 0.92,
                color=color, label=per, edgecolor="white", linewidth=0.6)
    ax.set_yticks(list(y), piv.index)
    ax.set_xlabel("% de los estudios del periodo (un estudio puede tener varias áreas)")
    ax.grid(axis="y", visible=False)
    ax.legend(frameon=False, loc="lower right", title="Periodo de inicio")
    titulo(ax, "¿Qué se investiga? Áreas terapéuticas por periodo",
           "Top 10 áreas en 2020-2026; clasificación por reglas sobre el nombre de la condición")
    pie(fig)
    fig.savefig(FIG / "fig02_areas_terapeuticas.png")
    plt.close(fig)
    md += ["## A2 · Áreas terapéuticas\n", tabla_md(a2), ""]

    # ---------------- A3 · Condiciones ----------------
    (a3,) = resultados(con, "03_condiciones_principales.sql")
    md += ["## A3 · Condiciones principales por área\n", tabla_md(a3), ""]

    # ---------------- A4 · Patrocinadores ----------------
    a4_top, a4_clase, a4_conc = resultados(con, "04_patrocinadores.sql")
    d = a4_top.iloc[::-1]
    colores = [AZUL if c == "INDUSTRY" else NARANJA for c in d.clase]
    fig, ax = plt.subplots(figsize=(10, 6.2))
    ax.barh(d.patrocinador.str.slice(0, 55), d.estudios, color=colores, height=0.7)
    for i, (v, p) in enumerate(zip(d.estudios, d.pct)):
        ax.text(v + 3, i, f"{v}  ({float(p):.1f} %)", va="center", fontsize=8.5, color=TEXTO)
    ax.grid(axis="y", visible=False)
    ax.set_xlabel("Estudios como patrocinador principal")
    from matplotlib.patches import Patch
    ax.legend(handles=[Patch(color=AZUL, label="Industria"), Patch(color=NARANJA, label="No industria")],
              frameon=False, loc="lower right")
    titulo(ax, "¿Quién financia? Los 15 patrocinadores principales",
           f"Los 15 concentran {float(a4_top.pct_acumulado.iloc[-1]):.0f} % de los estudios; "
           f"CR4 = {float(a4_conc.cr4_pct.iloc[0]):.1f} %, HHI = {int(a4_conc.hhi.iloc[0])} (mercado no concentrado)")
    pie(fig)
    fig.savefig(FIG / "fig03_patrocinadores.png")
    plt.close(fig)
    md += ["## A4 · Patrocinadores\n", tabla_md(a4_top), "", tabla_md(a4_clase), "", tabla_md(a4_conc), ""]

    # ---------------- A5 · Entidades ----------------
    a5, a5_conc = resultados(con, "05_geografia_entidades.sql")
    d = a5.sort_values("estudios_por_millon", ascending=True)
    nacional = float(a5_conc.estudios_con_sede_mx.iloc[0]) / 126.014024
    colores = [AZUL if float(v) >= nacional else GRIS for v in d.estudios_por_millon]
    fig, ax = plt.subplots(figsize=(9.5, 8.6))
    ax.barh(d.entidad, d.estudios_por_millon.astype(float), color=colores, height=0.72)
    ax.axvline(nacional, color=TEXTO2, linewidth=1, linestyle="--", zorder=0)
    ax.text(nacional + 4, len(d) - 0.35, f"Promedio nacional: {nacional:.0f} por millón",
            fontsize=8.5, color=TEXTO2, va="bottom")
    for i, (v, n) in enumerate(zip(d.estudios_por_millon, d.estudios)):
        ax.text(float(v) + 3, i, f"{float(v):.0f}  ({n} estudios)", va="center", fontsize=7.8, color=TEXTO)
    ax.grid(axis="y", visible=False)
    ax.set_xlabel("Estudios por millón de habitantes (población: Censo 2020, INEGI)")
    titulo(ax, "¿Dónde se investiga? Intensidad por entidad federativa",
           f"CDMX, Jalisco y Nuevo León participan en {float(a5_conc.pct_en_cdmx_jal_nl.iloc[0]):.0f} % de los estudios")
    pie(fig)
    fig.savefig(FIG / "fig04_entidades.png")
    plt.close(fig)
    md += ["## A5 · Entidades federativas\n", tabla_md(a5), "", tabla_md(a5_conc), ""]

    # ---------------- A6 · Ciudades e instituciones ----------------
    a6_c, a6_anon, a6_inst = resultados(con, "06_ciudades_instituciones.sql")
    md += ["## A6 · Ciudades, anonimización e instituciones\n", tabla_md(a6_c), "",
           tabla_md(a6_anon), "", tabla_md(a6_inst), ""]

    # ---------------- A7 · Multinacionalidad ----------------
    a7_perfil, a7_rol, a7_socios = resultados(con, "07_multinacionalidad.sql")
    piv = a7_rol.pivot_table(index="sector", columns="rol_mexico", values="pct_sector", aggfunc="first").fillna(0)
    fig, ax = plt.subplots(figsize=(10, 3.2))
    izq = [0.0] * len(piv)
    for k, col in enumerate(piv.columns):
        vals = piv[col].astype(float).tolist()
        ax.barh(piv.index, vals, left=izq, color=RAMPA[::-1][k], height=0.55,
                label=col.split(". ", 1)[1], edgecolor="white", linewidth=2)
        for i, v in enumerate(vals):
            if v >= 7:
                ax.text(izq[i] + v / 2, i, f"{v:.0f} %", ha="center", va="center", fontsize=9,
                        color="white" if k in (0, 1) else TEXTO)
        izq = [a + b for a, b in zip(izq, vals)]
    ax.set_xlim(0, 100)
    ax.grid(visible=False)
    ax.set_xlabel("% de los estudios del sector")
    ax.legend(frameon=False, loc="center left", bbox_to_anchor=(1.01, 0.5), fontsize=8.8,
              title="Sedes en México", title_fontsize=9)
    titulo(ax, "El papel de México en cada estudio",
           "Proporción de las sedes del estudio que están en México")
    pie(fig, FUENTE)
    fig.savefig(FIG / "fig05_rol_mexico.png")
    plt.close(fig)
    md += ["## A7 · Multinacionalidad\n", tabla_md(a7_perfil), "", tabla_md(a7_rol), "", tabla_md(a7_socios), ""]

    # ---------------- A8 · Diseño ----------------
    a8_fase, a8_rigor, a8_tipos = resultados(con, "08_diseno_y_fases.sql")
    md += ["## A8 · Diseño\n", tabla_md(a8_fase), "", tabla_md(a8_rigor), "", tabla_md(a8_tipos), ""]

    # ---------------- A9 · Desempeño ----------------
    a9_term, a9_q, a9_dur = resultados(con, "09_desempeno.sql")
    md += ["## A9 · Desempeño\n", tabla_md(a9_term), "", tabla_md(a9_q), "", tabla_md(a9_dur), ""]

    # ---------------- A10 · Transparencia ----------------
    a10_reg, a10_res, a10_pat = resultados(con, "10_transparencia.sql")
    fig, (ax, ax2) = plt.subplots(1, 2, figsize=(11, 4.2), width_ratios=[2.2, 1])
    for sector, color in (("Industria", AZUL), ("No industria", NARANJA)):
        d = a10_reg[a10_reg.sector == sector]
        ax.plot(d.anio.astype(int), d.promedio_movil_3a.astype(float), color=color, linewidth=2, label=sector)
        ult = d.iloc[-1]
        ax.text(int(ult.anio) + 0.3, float(ult.promedio_movil_3a), f"{float(ult.promedio_movil_3a):.0f} %",
                va="center", fontsize=9, color=TEXTO)
    ax.set_ylim(0, 100)
    ax.set_xticks(range(2005, 2026, 5))
    ax.set_ylabel("% registrado a tiempo (prom. móvil 3 años)")
    ax.legend(frameon=False, loc="lower right")
    titulo(ax, "Registro prospectivo", "Registrado a más tardar 30 días después de iniciar")
    ax2.bar(a10_res.sector, a10_res.pct_con_resultados.astype(float), color=[AZUL, NARANJA], width=0.55)
    for i, (v, n) in enumerate(zip(a10_res.pct_con_resultados, a10_res.estudios_elegibles)):
        ax2.text(i, float(v) + 2, f"{float(v):.0f} %\n(de {n})", ha="center", fontsize=9, color=TEXTO)
    ax2.set_ylim(0, 100)
    ax2.grid(axis="x", visible=False)
    titulo(ax2, "Resultados publicados", "Fase 2-4 concluidos hace ≥12 meses")
    pie(fig)
    fig.savefig(FIG / "fig06_transparencia.png")
    plt.close(fig)
    md += ["## A10 · Transparencia\n", tabla_md(a10_reg), "", tabla_md(a10_res), "", tabla_md(a10_pat), ""]

    # ---------------- A11 · COVID-19 ----------------
    a11, a11_fase = resultados(con, "11_covid19.sql")
    fig, ax = plt.subplots(figsize=(9, 4.2))
    a11 = a11.astype({"anio": int})
    ax.bar(a11.anio, a11.no_covid, color=GRIS, width=0.7, label="Otras áreas", edgecolor="white", linewidth=1)
    ax.bar(a11.anio, a11.covid, bottom=a11.no_covid, color=NARANJA, width=0.7, label="COVID-19",
           edgecolor="white", linewidth=1)
    for _, r in a11[a11.covid > 0].iterrows():
        ax.text(r.anio, r.estudios + 4, f"{float(r.pct_covid):.0f} %", ha="center", fontsize=9, color=TEXTO)
    ax.set_ylabel("Estudios que inician")
    ax.legend(frameon=False, loc="upper left")
    ax.grid(axis="x", visible=False)
    titulo(ax, "El efecto COVID-19", "Porcentaje sobre la barra: estudios de COVID-19 entre los que iniciaron ese año")
    pie(fig)
    fig.savefig(FIG / "fig07_covid19.png")
    plt.close(fig)
    md += ["## A11 · COVID-19\n", tabla_md(a11), "", tabla_md(a11_fase), ""]

    # ---------------- Figura de normalización ----------------
    # Misma consulta que sql/04_normalizacion/02_dependencias_multivaluadas.sql (parte 1)
    texto = (RAIZ / "sql" / "04_normalizacion" / "02_dependencias_multivaluadas.sql").read_text(encoding="utf-8")
    consulta = texto[texto.index("WITH n AS ("):texto.index("  FROM n;") + len("  FROM n")]
    with con.cursor() as cur:
        cur.execute("SELECT count(*) FROM staging.ctg_crudo")
        crudo = int(cur.fetchone()[0])
        cur.execute(consulta)
        fila = cur.fetchone()
        cols = [d.name for d in cur.description]
        res = dict(zip(cols, fila))
        universal = float(str(res["filas_relacion_universal_1nf"]).strip())
        total_4nf = int(res["filas_tras_cortes_de_fagin"])
    fig, ax = plt.subplots(figsize=(9.5, 3.1))
    etiquetas = ["CSV original (30 columnas, listas en celdas)",
                 "Relación universal en 1NF (una celda, un valor)",
                 "Tras los cortes de Fagin (estudio + 10 tablas de listas)"]
    valores = [float(crudo), universal, float(total_4nf)]
    ax.barh(etiquetas[::-1], valores[::-1], color=[AZUL, NARANJA, GRIS], height=0.6)
    ax.set_xscale("log")
    for i, v in enumerate(valores[::-1]):
        txt = f"≈ {v / 1e9:.2f} mil millones de filas" if v >= 1e8 else f"{v:,.0f} filas".replace(",", " ")
        ax.text(v * 1.3, i, txt, va="center", fontsize=9.5, color=TEXTO)
    print(f"crudo={crudo}, universal_1nf={universal:.4g}, filas_4nf={total_4nf}")
    ax.set_xlim(1e3, 1e11)
    ax.grid(axis="y", visible=False)
    ax.set_xlabel("Filas (escala logarítmica)")
    titulo(ax, "Por qué 4NF: el costo de guardar listas independientes en una sola tabla",
           "Atomizar las 10 listas de cada estudio en una tabla obliga a combinarlas todas entre sí")
    pie(fig, "Cálculo: Σ por estudio del producto del tamaño de sus listas (sql/04_normalizacion/02_dependencias_multivaluadas.sql).")
    fig.savefig(FIG / "fig08_normalizacion.png")
    plt.close(fig)

    (RES / "tablas_readme.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    con.close()
    print("Figuras en", FIG, "· tablas en", RES / "tablas_readme.md")


if __name__ == "__main__":
    main()
