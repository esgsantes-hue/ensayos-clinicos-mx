#!/usr/bin/env python3
"""
Descarga el conjunto de datos del proyecto desde la API pública v2 de
ClinicalTrials.gov (National Library of Medicine, NIH, EE. UU.).

Filtro: estudios con al menos una sede (Location) cuyo país es México.
Formato: CSV plano de 30 columnas, el mismo que ofrece el botón "Download"
del sitio web. Las listas vienen en una sola celda separadas por "|".

Uso:
    python scripts/descargar_datos.py                  # descarga a data/raw/
    python scripts/descargar_datos.py --salida otra.csv

Solo usa la biblioteca estándar de Python (no requiere instalar nada).
La API entrega páginas de hasta 1 000 estudios; el script sigue el
encabezado HTTP `x-next-page-token` hasta terminar y escribe el
encabezado del CSV una sola vez.

Nota: la limpieza y transformación del proyecto se hacen EXCLUSIVAMENTE
en SQL (ver carpeta sql/). Este script solo descarga el archivo original
sin modificar su contenido.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

# Algunas celdas (p. ej. "Locations" de estudios multinacionales con cientos
# de sedes) superan el límite por defecto del módulo csv (128 KiB).
csv.field_size_limit(1 << 30)

API = "https://clinicaltrials.gov/api/v2"
# Expresión Essie: el país de alguna sede es México (excluye "New Mexico", EE. UU.)
FILTRO = "AREA[LocationCountry]Mexico"
TAM_PAGINA = 1000
UA = "Mozilla/5.0 (proyecto-final-bases-de-datos; descarga academica)"


def _get(url: str, intentos: int = 5) -> tuple[bytes, dict]:
    """GET con reintentos exponenciales; devuelve (cuerpo, encabezados)."""
    for i in range(intentos):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=120) as resp:
                return resp.read(), dict(resp.headers)
        except Exception as exc:  # noqa: BLE001
            espera = 2 ** i
            print(f"  aviso: {exc!r}; reintento en {espera}s", file=sys.stderr)
            time.sleep(espera)
    raise RuntimeError(f"No se pudo descargar: {url}")


def version_api() -> dict:
    cuerpo, _ = _get(f"{API}/version")
    return json.loads(cuerpo)


def descargar(salida: Path) -> dict:
    params = {
        "query.locn": FILTRO,
        "format": "csv",
        "pageSize": str(TAM_PAGINA),
    }
    token = None
    filas = 0
    paginas = 0
    encabezado = None
    salida.parent.mkdir(parents=True, exist_ok=True)
    with salida.open("w", newline="", encoding="utf-8") as f:
        escritor = csv.writer(f, lineterminator="\n")
        while True:
            p = dict(params)
            if token:
                p["pageToken"] = token
            url = f"{API}/studies?{urllib.parse.urlencode(p)}"
            cuerpo, enc = _get(url)
            lector = csv.reader(io.StringIO(cuerpo.decode("utf-8-sig")))
            primera = next(lector, None)
            if encabezado is None:
                # Solo la primera página trae el renglón de encabezado.
                encabezado = primera
                escritor.writerow(encabezado)
            elif primera is not None and primera != encabezado:
                # Las páginas siguientes empiezan directamente con datos.
                if len(primera) != len(encabezado):
                    raise RuntimeError("Número de columnas inesperado")
                escritor.writerow(primera)
                filas += 1
            for fila in lector:
                if len(fila) != len(encabezado):
                    raise RuntimeError("Número de columnas inesperado")
                escritor.writerow(fila)
                filas += 1
            paginas += 1
            token = enc.get("x-next-page-token") or enc.get("X-Next-Page-Token")
            print(f"  página {paginas}: {filas} estudios acumulados")
            if not token:
                break
    return {"filas": filas, "paginas": paginas, "columnas": len(encabezado or [])}


def sha256(ruta: Path) -> str:
    h = hashlib.sha256()
    with ruta.open("rb") as f:
        for bloque in iter(lambda: f.read(1 << 20), b""):
            h.update(bloque)
    return h.hexdigest()


def main() -> None:
    raiz = Path(__file__).resolve().parents[1]
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[1])
    ap.add_argument("--salida", type=Path,
                    default=raiz / "data" / "raw" / "ctg_estudios_mexico.csv")
    args = ap.parse_args()

    v = version_api()
    print(f"API {v.get('apiVersion')} · corte de datos {v.get('dataTimestamp')}")
    info = descargar(args.salida)
    meta = {
        "fuente": "ClinicalTrials.gov API v2 (https://clinicaltrials.gov/data-api/api)",
        "consulta": {"query.locn": FILTRO, "format": "csv"},
        "version_api": v.get("apiVersion"),
        "corte_de_datos": v.get("dataTimestamp"),
        "descargado_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "archivo": args.salida.name,
        "sha256": sha256(args.salida),
        **info,
    }
    (args.salida.parent / "metadatos_descarga.json").write_text(
        json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(meta, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
