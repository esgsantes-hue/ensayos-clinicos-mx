-- =====================================================================
-- 06_distribucion_categorica.sql      Etapa 2 · Distribución categórica
-- Pregunta: ¿cuántos registros hay en cada categoría de los atributos
-- categóricos? Para los atributos multivaluados se cuenta por elemento.
-- La función de ventana sum() OVER (PARTITION BY ...) da el porcentaje
-- dentro de cada atributo sin una subconsulta por atributo.
-- =====================================================================
WITH categorias AS (
    SELECT 'study_status' AS atributo, study_status AS categoria FROM staging.ctg_crudo UNION ALL
    SELECT 'study_type',               study_type                FROM staging.ctg_crudo UNION ALL
    SELECT 'sex',                      sex                       FROM staging.ctg_crudo UNION ALL
    SELECT 'funder_type',              funder_type               FROM staging.ctg_crudo UNION ALL
    SELECT 'study_results',            study_results             FROM staging.ctg_crudo UNION ALL
    -- multivaluados: un registro por elemento de la lista
    SELECT 'phases (elemento)',        p      FROM staging.ctg_crudo, string_to_table(phases, '|') p UNION ALL
    SELECT 'age (elemento)',           a      FROM staging.ctg_crudo, string_to_table(age, ', ') a UNION ALL
    SELECT 'intervention type (elemento)', split_part(i, ': ', 1)
                                              FROM staging.ctg_crudo, string_to_table(interventions, '|') i UNION ALL
    -- componentes de Study Design (pares "clave: valor")
    SELECT 'design: Allocation',       substring(study_design FROM 'Allocation: ([A-Z_]+)')         FROM staging.ctg_crudo UNION ALL
    SELECT 'design: Masking',          substring(study_design FROM 'Masking: ([A-Z_]+)')            FROM staging.ctg_crudo UNION ALL
    SELECT 'design: Primary Purpose',  substring(study_design FROM 'Primary Purpose: ([A-Z_]+)')    FROM staging.ctg_crudo UNION ALL
    SELECT 'design: Intervention Model', substring(study_design FROM 'Intervention Model: ([A-Z_]+)') FROM staging.ctg_crudo
)
SELECT atributo,
       coalesce(categoria, '(nulo)')                                        AS categoria,
       count(*)                                                             AS registros,
       round(100.0 * count(*) / sum(count(*)) OVER (PARTITION BY atributo), 2) AS pct
  FROM categorias
 GROUP BY atributo, categoria
 ORDER BY atributo, registros DESC;

-- Países de las sedes (último componente de cada elemento de Locations).
SELECT regexp_replace(s, '^.*, ', '')               AS pais,
       count(*)                                     AS sedes,
       count(DISTINCT c.nct_number)                 AS estudios,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS pct_sedes
  FROM staging.ctg_crudo c, string_to_table(c.locations, '|') s
 GROUP BY 1
 ORDER BY sedes DESC
 LIMIT 20;

-- Combinaciones de fases (la celda completa, antes de separar la lista).
SELECT coalesce(phases, '(nulo)') AS phases, count(*) AS estudios
  FROM staging.ctg_crudo
 GROUP BY 1 ORDER BY 2 DESC;
