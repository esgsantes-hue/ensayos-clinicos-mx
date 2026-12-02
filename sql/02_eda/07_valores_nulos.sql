-- =====================================================================
-- 07_valores_nulos.sql                       Etapa 2 · Valores nulos
-- Pregunta: ¿cuántos valores nulos hay en cada columna?
-- Se cuenta como nulo tanto NULL como la cadena vacía.
-- =====================================================================

-- 1) Nulos por columna (función dinámica perfil_columnas).
SELECT posicion, columna, nulos, pct_nulos
  FROM staging.perfil_columnas('staging', 'ctg_crudo')
 ORDER BY nulos DESC, posicion;

-- 2) Los nulos no son aleatorios: dependen del tipo de estudio.
--    Un estudio observacional no tiene fases ni asignación aleatoria.
SELECT study_type,
       count(*)                                         AS estudios,
       count(*) FILTER (WHERE phases IS NULL)           AS sin_fase,
       count(*) FILTER (WHERE interventions IS NULL)    AS sin_intervenciones,
       count(*) FILTER (WHERE study_design IS NULL)     AS sin_diseno,
       count(*) FILTER (WHERE enrollment IS NULL)       AS sin_participantes,
       count(*) FILTER (WHERE results_first_posted IS NULL) AS sin_resultados
  FROM staging.ctg_crudo
 GROUP BY study_type
 ORDER BY estudios DESC;

-- 3) Nulos "disfrazados": valores que significan ausencia sin ser NULL.
SELECT 'phases = NA (no aplica)'          AS caso, count(*) AS registros FROM staging.ctg_crudo WHERE phases = 'NA'
UNION ALL
SELECT 'enrollment = 0',                            count(*) FROM staging.ctg_crudo WHERE enrollment = '0'
UNION ALL
SELECT 'sede sin institución (solo ciudad y país)', count(*)
  FROM staging.ctg_crudo, string_to_table(locations, '|') s
 WHERE cardinality(string_to_array(s, ', ')) <= 2
UNION ALL
SELECT 'sede con texto genérico (Many/Multiple Locations...)', count(*)
  FROM staging.ctg_crudo, string_to_table(locations, '|') s
 WHERE s ~* '(many|multiple) (locations|cities|sites)|for additional information';
