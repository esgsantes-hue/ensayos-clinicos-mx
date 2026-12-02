-- =====================================================================
-- 08_inconsistencias.sql                       Etapa 2 · Inconsistencias
-- Pregunta: ¿qué registros contradicen reglas del dominio o entre sí?
-- Cada consulta devuelve el número de casos; al final se listan ejemplos.
-- Corte de los datos: 2026-12-01 (fecha de referencia para "futuro").
-- =====================================================================
WITH c AS (
    SELECT *,
           staging.fn_fecha(start_date)              AS f_inicio,
           staging.fn_fecha(primary_completion_date) AS f_fin_primaria,
           staging.fn_fecha(completion_date)         AS f_fin,
           staging.fn_fecha(first_posted)            AS f_publicado,
           staging.fn_fecha(results_first_posted)    AS f_resultados,
           staging.fn_fecha(last_update_posted)      AS f_actualizado
      FROM staging.ctg_crudo
)
SELECT regla, casos FROM (
    SELECT 1 AS n, 'Fin del estudio anterior a su inicio' AS regla,
           count(*) FILTER (WHERE f_fin < f_inicio) AS casos FROM c
    UNION ALL
    SELECT 2, 'Fin primario posterior al fin del estudio',
           count(*) FILTER (WHERE f_fin_primaria > f_fin) FROM c
    UNION ALL
    SELECT 3, 'Resultados publicados antes de registrar el estudio',
           count(*) FILTER (WHERE f_resultados < f_publicado) FROM c
    UNION ALL
    SELECT 4, 'Última actualización anterior al registro',
           count(*) FILTER (WHERE f_actualizado < f_publicado) FROM c
    UNION ALL
    SELECT 5, 'COMPLETED con fecha de fin en el futuro',
           count(*) FILTER (WHERE study_status = 'COMPLETED' AND f_fin > DATE '2026-12-01') FROM c
    UNION ALL
    SELECT 6, 'RECRUITING / NOT_YET_RECRUITING con fin ya vencido',
           count(*) FILTER (WHERE study_status IN ('RECRUITING', 'NOT_YET_RECRUITING')
                              AND f_fin < DATE '2026-12-01') FROM c
    UNION ALL
    SELECT 7, 'NOT_YET_RECRUITING con inicio en el pasado',
           count(*) FILTER (WHERE study_status = 'NOT_YET_RECRUITING' AND f_inicio < DATE '2026-12-01') FROM c
    UNION ALL
    SELECT 8, 'WITHDRAWN (retirado) con participantes > 0',
           count(*) FILTER (WHERE study_status = 'WITHDRAWN' AND enrollment::int > 0) FROM c
    UNION ALL
    SELECT 9, 'COMPLETED con 0 participantes',
           count(*) FILTER (WHERE study_status = 'COMPLETED' AND enrollment = '0') FROM c
    UNION ALL
    SELECT 10, 'Estudio observacional con fase clínica asignada',
           count(*) FILTER (WHERE study_type = 'OBSERVATIONAL' AND phases IS NOT NULL) FROM c
    UNION ALL
    SELECT 11, 'Sexo FEMALE y condición de próstata',
           count(*) FILTER (WHERE sex = 'FEMALE' AND conditions ~* 'prostat') FROM c
    UNION ALL
    SELECT 12, 'Sexo MALE y condición ginecológica / embarazo',
           count(*) FILTER (WHERE sex = 'MALE' AND conditions ~* 'ovar|cervical cancer|endometri|pregnan|menopaus') FROM c
    UNION ALL
    SELECT 13, 'Masking con nivel pero sin roles enmascarados',
           count(*) FILTER (WHERE study_design ~ 'Masking: (SINGLE|DOUBLE|TRIPLE|QUADRUPLE)( \||$)') FROM c
    UNION ALL
    SELECT 14, 'Texto con caracteres mal codificados (mojibake Ã / Â)',
           count(*) FILTER (WHERE concat_ws(' ', study_title, sponsor, collaborators, conditions, locations) ~ '[ÃÂ]') FROM c
) r
ORDER BY n;

-- 15) Intervención con el mismo nombre y dos tipos en el mismo estudio:
--     refuta la dependencia (nct, nombre) -> tipo.
SELECT nct_number, split_part(i, ': ', 2) AS nombre,
       string_agg(DISTINCT split_part(i, ': ', 1), ', ') AS tipos
  FROM staging.ctg_crudo, string_to_table(interventions, '|') i
 GROUP BY nct_number, split_part(i, ': ', 2)
HAVING count(DISTINCT split_part(i, ': ', 1)) > 1;

-- 16) Sedes en México: el texto de la sede no tiene una estructura fija.
--     Número de componentes separados por ", " (institución, ciudad,
--     estado, CP y país son opcionales y la institución puede traer comas).
SELECT cardinality(string_to_array(s, ', ')) AS componentes, count(*) AS sedes_mx
  FROM staging.ctg_crudo, string_to_table(locations, '|') s
 WHERE s LIKE '%, Mexico'
 GROUP BY 1 ORDER BY 1;

-- 17) Grafías distintas para la Ciudad de México en el componente previo
--     al CP/país (estado o ciudad): una misma entidad, decenas de formas.
SELECT token, count(*) AS sedes
  FROM (SELECT (string_to_array(regexp_replace(s, ', \d{3,6}, Mexico$|, Mexico$', ''), ', '))
                 [cardinality(string_to_array(regexp_replace(s, ', \d{3,6}, Mexico$|, Mexico$', ''), ', '))] AS token
          FROM staging.ctg_crudo, string_to_table(locations, '|') s
         WHERE s LIKE '%, Mexico') t
 WHERE token ~* 'mex|m[eé]x|d\.? ?f|distrito|federal|cdmx'
 GROUP BY token
 ORDER BY sedes DESC;

-- 18) Códigos postales mexicanos mal formados (deben tener 5 dígitos).
SELECT length(cp) AS digitos, count(*) AS sedes, string_agg(DISTINCT cp, ', ') FILTER (WHERE length(cp) <> 5) AS ejemplos
  FROM (SELECT substring(s FROM ', (\d{3,6}), Mexico$') AS cp
          FROM staging.ctg_crudo, string_to_table(locations, '|') s
         WHERE s LIKE '%, Mexico') t
 WHERE cp IS NOT NULL
 GROUP BY 1 ORDER BY 1;
