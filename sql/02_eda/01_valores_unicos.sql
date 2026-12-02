-- =====================================================================
-- 01_valores_unicos.sql                 Etapa 2 · Atributos con valores únicos
-- Pregunta: ¿qué columnas contienen solo valores únicos (candidatas a
-- identificador) y cuáles "casi" lo son?
-- =====================================================================

-- 1) Perfil de todas las columnas con la función dinámica de 03_funciones_apoyo.
--    todos_unicos = true  <=>  #distintos = #filas (y sin nulos).
SELECT posicion, columna, filas, distintos, todos_unicos,
       round(100.0 * distintos / filas, 2) AS pct_distintos
  FROM staging.perfil_columnas('staging', 'ctg_crudo')
 ORDER BY pct_distintos DESC, posicion;

-- 2) La llave natural NCT Number no se repite (0 filas = único).
SELECT nct_number, count(*) AS veces
  FROM staging.ctg_crudo
 GROUP BY nct_number
HAVING count(*) > 1;

-- 3) ¿Study URL es un identificador independiente o se deriva del NCT?
SELECT count(*) FILTER (WHERE study_url = 'https://clinicaltrials.gov/study/' || nct_number)
           AS url_derivable_del_nct,
       count(*) AS total
  FROM staging.ctg_crudo;

-- 4) Columnas "casi únicas": títulos, resúmenes y otros identificadores que
--    se repiten entre estudios distintos (posibles registros hermanos o
--    duplicados de registro).
SELECT 'study_title' AS columna, study_title AS valor, count(*) AS estudios,
       string_agg(nct_number, ', ' ORDER BY nct_number) AS ncts
  FROM staging.ctg_crudo GROUP BY study_title HAVING count(*) > 1
UNION ALL
SELECT 'other_ids', other_ids, count(*), string_agg(nct_number, ', ' ORDER BY nct_number)
  FROM staging.ctg_crudo GROUP BY other_ids HAVING count(*) > 1
ORDER BY columna, estudios DESC, valor
LIMIT 30;

-- 5) Resumen: cuántos valores repetidos hay en las columnas casi únicas.
SELECT 'study_title'   AS columna, count(*) - count(DISTINCT study_title)   AS filas_repetidas FROM staging.ctg_crudo
UNION ALL
SELECT 'brief_summary',            count(*) - count(DISTINCT brief_summary)            FROM staging.ctg_crudo
UNION ALL
SELECT 'other_ids',                count(*) - count(DISTINCT other_ids)                FROM staging.ctg_crudo;
