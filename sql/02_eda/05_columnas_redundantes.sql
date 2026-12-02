-- =====================================================================
-- 05_columnas_redundantes.sql           Etapa 2 · Columnas redundantes
-- Pregunta: ¿qué columnas se pueden calcular a partir de otras y, por lo
-- tanto, conviene no almacenar? Una columna es redundante si una
-- dependencia la determina por completo (X -> columna) y X ya se guarda.
-- =====================================================================

-- 1) Study URL se obtiene del NCT: nct_number -> study_url (y al revés).
SELECT count(*) AS estudios,
       count(*) FILTER (WHERE study_url = 'https://clinicaltrials.gov/study/' || nct_number) AS url_reconstruible
  FROM staging.ctg_crudo;

-- 2) Study Results ('YES'/'NO') se obtiene de Results First Posted:
--    'YES' exactamente cuando hay fecha de publicación de resultados.
SELECT study_results,
       (results_first_posted IS NOT NULL) AS tiene_fecha_resultados,
       count(*) AS estudios
  FROM staging.ctg_crudo
 GROUP BY 1, 2
 ORDER BY 1, 2;

-- 3) Funder Type depende del patrocinador: sponsor -> funder_type.
--    Comprobación al estilo del curso: pares de filas iguales en el lado
--    izquierdo y distintas en el derecho (0 pares = la instancia la cumple).
SELECT count(*) AS pares_que_violan
  FROM staging.ctg_crudo a
  JOIN staging.ctg_crudo b
    ON a.fila_id < b.fila_id
   AND a.sponsor = b.sponsor
   AND a.funder_type <> b.funder_type;

--    ...y cuántas veces se repite el mismo hecho «X es INDUSTRY» (redundancia).
SELECT count(*)                         AS filas,
       count(DISTINCT sponsor)          AS hechos_distintos,
       count(*) - count(DISTINCT sponsor) AS copias_redundantes
  FROM staging.ctg_crudo;

-- 4) El nivel de enmascaramiento (Masking: SINGLE/DOUBLE/...) ¿se deduce
--    del número de roles enmascarados entre paréntesis?
WITH m AS (
    SELECT substring(study_design FROM 'Masking: ([A-Z_]+)')            AS nivel,
           substring(study_design FROM 'Masking: [A-Z_]+ \(([^)]*)\)') AS roles
      FROM staging.ctg_crudo
     WHERE study_design LIKE '%Masking:%'
)
SELECT nivel,
       coalesce(cardinality(string_to_array(roles, ', ')), 0) AS num_roles,
       count(*) AS estudios
  FROM m
 GROUP BY 1, 2
 ORDER BY 1, 2;

-- Conclusión documentada en el README:
--   * study_url y study_results son 100 % derivables  -> no se almacenan.
--   * funder_type depende del patrocinador            -> va a la entidad organización.
--   * masking casi siempre coincide con #roles, pero 142 registros traen el
--     nivel sin roles                                  -> se conservan ambos.
