#!/usr/bin/env bash
# =====================================================================
# reconstruir_todo.sh — reproduce el proyecto completo desde cero:
#   crea la base, carga el CSV a staging, corre el EDA, limpia, normaliza,
#   valida, crea índices/vistas/auditoría y ejecuta el análisis.
# Los resultados de cada consulta se guardan en docs/resultados/.
#
# Uso (desde la raíz del repositorio):
#   bash scripts/reconstruir_todo.sh
# Variables de conexión (valores por defecto = entorno labs-setup del curso):
#   PGHOST=localhost PGPORT=5423 PGUSER=postgres PGPASSWORD=password
# =====================================================================
set -euo pipefail

cd "$(dirname "$0")/.."
export PGHOST="${PGHOST:-localhost}"
export PGPORT="${PGPORT:-5423}"
export PGUSER="${PGUSER:-postgres}"
export PGPASSWORD="${PGPASSWORD:-password}"
BD=ensayos_mx
RES=docs/resultados
mkdir -p "$RES"

command -v psql >/dev/null || { echo "ERROR: se necesita psql (cliente de PostgreSQL) en el PATH"; exit 1; }

# 0) Datos: si solo está el snapshot comprimido, se descomprime.
CSV=data/raw/ctg_estudios_mexico.csv
if [[ ! -f "$CSV" ]]; then
    if [[ -f "$CSV.gz" ]]; then
        echo "· Descomprimiendo $CSV.gz"
        gunzip -k "$CSV.gz"
    else
        echo "ERROR: falta $CSV. Descárgalo con: python scripts/descargar_datos.py"; exit 1
    fi
fi

correr () {            # correr <base> <archivo.sql> [salida]
    local base=$1 archivo=$2 salida=${3:-/dev/null}
    printf '  %-60s' "$archivo"
    local t0=$SECONDS
    psql -X -q -v ON_ERROR_STOP=1 -P pager=off -d "$base" -f "$archivo" > "$salida" 2>&1 \
        || { echo " FALLÓ"; tail -20 "$salida"; exit 1; }
    echo " ok ($((SECONDS - t0)) s)"
}

echo "== 0. Configuración"
correr postgres sql/00_configuracion/00_crear_base.sql
correr $BD      sql/00_configuracion/01_esquemas.sql

echo "== 1. Staging (carga preliminar)"
correr $BD sql/01_staging/01_crear_tabla_cruda.sql
correr $BD sql/01_staging/02_cargar_csv.sql          "$RES/staging_02_carga.txt"
correr $BD sql/01_staging/03_funciones_apoyo.sql

echo "== 2. Análisis exploratorio (EDA)"
for f in sql/02_eda/*.sql; do
    correr $BD "$f" "$RES/eda_$(basename "$f" .sql).txt"
done

echo "== 3. Limpieza (solo SQL)"
correr $BD sql/03_limpieza/01_catalogos_referencia.sql
correr $BD sql/03_limpieza/02_estudio_limpio.sql      "$RES/limpieza_02_estudio.txt"
correr $BD sql/03_limpieza/03_listas_limpias.sql      "$RES/limpieza_03_listas.txt"
correr $BD sql/03_limpieza/04_sedes.sql               "$RES/limpieza_04_sedes.txt"
correr $BD sql/03_limpieza/05_resumen_limpieza.sql    "$RES/limpieza_05_resumen.txt"

echo "== 4. Normalización (hasta 4NF)"
correr $BD sql/04_normalizacion/01_dependencias_funcionales.sql   "$RES/norm_01_dependencias_funcionales.txt"
correr $BD sql/04_normalizacion/02_dependencias_multivaluadas.sql "$RES/norm_02_dependencias_multivaluadas.txt"
correr $BD sql/04_normalizacion/03_ddl_esquema_normalizado.sql
correr $BD sql/04_normalizacion/04_carga_normalizada.sql          "$RES/norm_04_carga.txt"
correr $BD sql/04_normalizacion/05_validacion_sin_perdida.sql     "$RES/norm_05_validacion_sin_perdida.txt"

echo "== 5. Índices, vistas y auditoría"
correr $BD sql/05_extras/01_indices.sql     "$RES/extra_01_indices.txt"
correr $BD sql/05_extras/02_vistas.sql
correr $BD sql/05_extras/03_auditoria.sql   "$RES/extra_03_auditoria.txt"

echo "== 6. Análisis de resultados"
for f in sql/06_analisis/*.sql; do
    correr $BD "$f" "$RES/analisis_$(basename "$f" .sql).txt"
done

echo
echo "Listo. Base '$BD' reconstruida; resultados en $RES/"
grep -h "sin pérdida\|REVISAR" "$RES/norm_05_validacion_sin_perdida.txt" | sed 's/^/  /'
