-- =====================================================================
-- 02_rango_fechas.sql                          Etapa 2 · Rango de fechas
-- Pregunta: ¿cuáles son las fechas mínimas y máximas de cada columna
-- temporal? ¿Qué formatos traen y cuántas están en el futuro respecto al
-- corte de los datos (2026-12-01)?
-- =====================================================================
WITH fechas AS (
    SELECT 'start_date'              AS columna, start_date              AS crudo FROM staging.ctg_crudo UNION ALL
    SELECT 'primary_completion_date',            primary_completion_date          FROM staging.ctg_crudo UNION ALL
    SELECT 'completion_date',                    completion_date                  FROM staging.ctg_crudo UNION ALL
    SELECT 'first_posted',                       first_posted                     FROM staging.ctg_crudo UNION ALL
    SELECT 'results_first_posted',               results_first_posted             FROM staging.ctg_crudo UNION ALL
    SELECT 'last_update_posted',                 last_update_posted               FROM staging.ctg_crudo
)
SELECT columna,
       min(staging.fn_fecha(crudo))                                   AS fecha_minima,
       max(staging.fn_fecha(crudo))                                   AS fecha_maxima,
       count(*) FILTER (WHERE crudo ~ '^\d{4}-\d{2}-\d{2}$')          AS formato_dia,
       count(*) FILTER (WHERE crudo ~ '^\d{4}-\d{2}$')                AS formato_mes,
       count(*) FILTER (WHERE crudo IS NULL)                          AS nulos,
       count(*) FILTER (WHERE staging.fn_fecha(crudo) > DATE '2026-12-01') AS en_el_futuro
  FROM fechas
 GROUP BY columna
 ORDER BY min(staging.fn_fecha(crudo));

-- Estudios con la fecha de inicio más antigua y más reciente.
(SELECT 'más antiguo' AS extremo, nct_number, start_date, study_status, left(study_title, 70) AS titulo
   FROM staging.ctg_crudo WHERE start_date IS NOT NULL
  ORDER BY staging.fn_fecha(start_date) ASC  LIMIT 3)
UNION ALL
(SELECT 'más reciente', nct_number, start_date, study_status, left(study_title, 70)
   FROM staging.ctg_crudo WHERE start_date IS NOT NULL
  ORDER BY staging.fn_fecha(start_date) DESC LIMIT 3);

-- Estudios por década de inicio (vista rápida de la serie temporal).
SELECT (extract(year FROM staging.fn_fecha(start_date))::int / 10) * 10 AS decada,
       count(*) AS estudios
  FROM staging.ctg_crudo
 GROUP BY 1
 ORDER BY 1 NULLS LAST;
