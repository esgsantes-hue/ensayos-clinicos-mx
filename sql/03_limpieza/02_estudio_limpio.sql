-- =====================================================================
-- 02_estudio_limpio.sql                        Etapa 2 · Limpieza (SQL)
-- Una fila por estudio con los atributos MONOVALUADOS ya limpios y con
-- su tipo de dato correcto. Las listas (condiciones, sedes, ...) se
-- limpian aparte en 03_listas_limpias.sql y 04_sedes.sql.
--
-- Decisiones de limpieza (cada una sale del análisis exploratorio):
--   * Textos: se recortan espacios, se colapsan espacios repetidos y se
--     repara el mojibake (fn_texto). El resumen conserva sus saltos de línea.
--   * Study Design (pares "clave: valor") se separa en 6 atributos atómicos.
--     Los roles enmascarados (lista entre paréntesis) van a su propia lista.
--   * Fechas 'YYYY-MM' -> día 1 del mes (2,024 fechas de inicio vienen así).
--   * Enrollment = 999999 es un valor centinela ("sin límite") -> NULL.
--   * Se ELIMINAN las columnas redundantes:
--       study_url     (= 'https://clinicaltrials.gov/study/' || NCT)
--       study_results (= 'YES' exactamente cuando hay fecha de resultados)
--   * El patrocinador se unifica con las organizaciones canónicas
--     (03_listas_limpias.sql); aquí se conserva el texto limpio.
-- =====================================================================
DROP TABLE IF EXISTS staging.estudio_limpio CASCADE;

CREATE TABLE staging.estudio_limpio AS
SELECT
    staging.fn_texto(c.nct_number)                                   AS nct_id,
    staging.fn_texto(c.study_title)                                  AS titulo,
    staging.fn_texto(c.acronym)                                      AS acronimo,
    upper(staging.fn_texto(c.study_status))                          AS estatus,
    NULLIF(btrim(staging.fn_reparar_mojibake(c.brief_summary)), '')  AS resumen,
    upper(staging.fn_texto(c.study_type))                            AS tipo_estudio,
    staging.fn_texto(c.sponsor)                                      AS patrocinador,
    upper(staging.fn_texto(c.funder_type))                           AS clase_patrocinador,
    upper(staging.fn_texto(c.sex))                                   AS sexo,
    CASE WHEN c.enrollment ~ '^\d+$' AND c.enrollment::int <> 999999
         THEN c.enrollment::int END                                  AS participantes,
    -- Study Design -> atributos atómicos
    substring(c.study_design FROM 'Allocation: ([A-Z_]+)')           AS asignacion,
    substring(c.study_design FROM 'Intervention Model: ([A-Z_]+)')   AS modelo_intervencion,
    substring(c.study_design FROM 'Masking: ([A-Z_]+)')              AS enmascaramiento,
    substring(c.study_design FROM 'Primary Purpose: ([A-Z_]+)')      AS proposito_principal,
    substring(c.study_design FROM 'Observational Model: ([A-Z_]+)')  AS modelo_observacional,
    substring(c.study_design FROM 'Time Perspective: ([A-Z_]+)')     AS perspectiva_temporal,
    -- Fechas
    staging.fn_fecha(c.start_date)                                   AS fecha_inicio,
    staging.fn_fecha(c.primary_completion_date)                      AS fecha_fin_primaria,
    staging.fn_fecha(c.completion_date)                              AS fecha_fin,
    staging.fn_fecha(c.first_posted)                                 AS fecha_registro,
    staging.fn_fecha(c.results_first_posted)                         AS fecha_resultados,
    staging.fn_fecha(c.last_update_posted)                           AS fecha_actualizacion
FROM staging.ctg_crudo c;

ALTER TABLE staging.estudio_limpio ADD PRIMARY KEY (nct_id);

COMMENT ON TABLE staging.estudio_limpio IS
    'Atributos monovaluados de cada estudio, limpios y tipados (sin columnas redundantes)';

-- Controles: una fila por estudio y tipos convertidos sin pérdida.
SELECT count(*)                                         AS estudios,
       count(*) FILTER (WHERE participantes IS NULL)    AS sin_participantes,
       count(*) FILTER (WHERE fecha_inicio IS NULL)     AS sin_fecha_inicio,
       count(*) FILTER (WHERE enmascaramiento IS NULL)  AS sin_enmascaramiento,
       count(*) FILTER (WHERE resumen ~ '[ÃÂ]')         AS resumen_con_mojibake
  FROM staging.estudio_limpio;
