-- =====================================================================
-- 03_estadisticas_numericas.sql          Etapa 2 · Estadísticas numéricas
-- Pregunta: ¿mínimo, máximo y promedio de los atributos numéricos?
-- El único numérico "natural" es Enrollment (participantes). Además se
-- miden atributos numéricos implícitos: tamaño de cada lista y duración.
-- =====================================================================

-- 1) Enrollment: ¿todos los valores son enteros válidos?
SELECT count(*) FILTER (WHERE enrollment ~ '^\d+$')  AS enteros_validos,
       count(*) FILTER (WHERE enrollment !~ '^\d+$') AS no_numericos,
       count(*) FILTER (WHERE enrollment IS NULL)    AS nulos
  FROM staging.ctg_crudo;

-- 2) Enrollment: estadísticos por tipo de estudio (mediana y cuartiles con
--    percentile_cont, porque el promedio se distorsiona con valores extremos).
SELECT study_type,
       count(enrollment)                                               AS n,
       min(enrollment::int)                                            AS minimo,
       max(enrollment::int)                                            AS maximo,
       round(avg(enrollment::int), 1)                                  AS promedio,
       percentile_cont(0.25) WITHIN GROUP (ORDER BY enrollment::int)   AS p25,
       percentile_cont(0.50) WITHIN GROUP (ORDER BY enrollment::int)   AS mediana,
       percentile_cont(0.75) WITHIN GROUP (ORDER BY enrollment::int)   AS p75,
       round(stddev_samp(enrollment::int), 1)                          AS desviacion
  FROM staging.ctg_crudo
 WHERE enrollment ~ '^\d+$'
 GROUP BY ROLLUP (study_type)
 ORDER BY study_type NULLS LAST;

-- 3) Atributos numéricos implícitos: elementos por lista (cardinalidad de
--    cada atributo multivaluado). Anticipa el tamaño de las tablas puente.
WITH tam AS (
    SELECT nct_number,
           cardinality(string_to_array(conditions, '|'))              AS n_condiciones,
           coalesce(cardinality(string_to_array(interventions, '|')), 0) AS n_intervenciones,
           coalesce(cardinality(string_to_array(collaborators, '|')), 0) AS n_colaboradores,
           cardinality(string_to_array(locations, '|'))               AS n_sedes,
           (SELECT count(DISTINCT regexp_replace(s, '^.*, ', ''))  -- último componente = país
              FROM string_to_table(locations, '|') s)                 AS n_paises
      FROM staging.ctg_crudo
)
SELECT medida, min(v) AS minimo, max(v) AS maximo, round(avg(v), 2) AS promedio,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY v) AS mediana, sum(v) AS total
  FROM (SELECT 'condiciones por estudio'    AS medida, n_condiciones    AS v FROM tam UNION ALL
        SELECT 'intervenciones por estudio',           n_intervenciones      FROM tam UNION ALL
        SELECT 'colaboradores por estudio',            n_colaboradores       FROM tam UNION ALL
        SELECT 'sedes por estudio',                    n_sedes               FROM tam UNION ALL
        SELECT 'países por estudio',                   n_paises              FROM tam) x
 GROUP BY medida
 ORDER BY medida;

-- 4) Duración planeada/real (meses) entre inicio y fin del estudio.
SELECT min(meses) AS minimo, max(meses) AS maximo, round(avg(meses), 1) AS promedio,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY meses) AS mediana
  FROM (SELECT (extract(year  FROM age(staging.fn_fecha(completion_date), staging.fn_fecha(start_date))) * 12
              + extract(month FROM age(staging.fn_fecha(completion_date), staging.fn_fecha(start_date))))::int AS meses
          FROM staging.ctg_crudo
         WHERE start_date IS NOT NULL AND completion_date IS NOT NULL) d;
