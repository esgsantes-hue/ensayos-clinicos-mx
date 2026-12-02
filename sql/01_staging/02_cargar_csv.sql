-- =====================================================================
-- 02_cargar_csv.sql                             Etapa 2: carga preliminar
-- Carga el CSV a staging.ctg_crudo con el meta-comando \copy de psql
-- (lee el archivo en la máquina del cliente; no requiere permisos de
-- superusuario en el servidor).
--
-- IMPORTANTE: ejecutar con psql DESDE LA RAÍZ DEL REPOSITORIO, porque la
-- ruta del archivo es relativa:
--     psql -h localhost -p 5423 -U postgres -d ensayos_mx -f sql/01_staging/02_cargar_csv.sql
--
-- Formato: CSV con encabezado, UTF-8. En formato CSV, un campo vacío sin
-- comillas se carga como NULL; uno con comillas ("") como cadena vacía.
-- =====================================================================
TRUNCATE staging.ctg_crudo RESTART IDENTITY;

\copy staging.ctg_crudo (nct_number, study_title, study_url, acronym, study_status, brief_summary, study_results, conditions, interventions, primary_outcome_measures, secondary_outcome_measures, other_outcome_measures, sponsor, collaborators, sex, age, phases, enrollment, funder_type, study_type, study_design, other_ids, start_date, primary_completion_date, completion_date, first_posted, results_first_posted, last_update_posted, locations, study_documents) FROM 'data/raw/ctg_estudios_mexico.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')

-- Verificación inmediata de la carga: filas, columnas y llave natural.
SELECT count(*)                         AS filas_cargadas,
       count(DISTINCT nct_number)       AS nct_distintos,
       (SELECT count(*)
          FROM information_schema.columns
         WHERE table_schema = 'staging'
           AND table_name   = 'ctg_crudo'
           AND column_name <> 'fila_id') AS columnas_originales
  FROM staging.ctg_crudo;
