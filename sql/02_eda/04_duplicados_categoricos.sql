-- =====================================================================
-- 04_duplicados_categoricos.sql        Etapa 2 · Duplicados categóricos
-- Pregunta: ¿hay categorías que representan lo mismo pero están escritas
-- distinto (mayúsculas, acentos, puntuación)? ¿Hay elementos repetidos
-- dentro de una misma lista?
-- Técnica: agrupar por staging.fn_clave(valor) y contar variantes.
-- =====================================================================

-- 1) Patrocinadores (Sponsor) con más de una grafía.
SELECT staging.fn_clave(sponsor)                       AS clave,
       count(DISTINCT sponsor)                         AS grafias,
       string_agg(DISTINCT sponsor, ' ‖ ')             AS variantes,
       count(*)                                        AS estudios
  FROM staging.ctg_crudo
 GROUP BY 1
HAVING count(DISTINCT sponsor) > 1
 ORDER BY estudios DESC;

-- 2) Organizaciones (patrocinador o colaborador) con más de una grafía.
WITH org AS (
    SELECT sponsor AS nombre FROM staging.ctg_crudo
    UNION ALL
    SELECT staging.fn_texto(c) FROM staging.ctg_crudo, string_to_table(collaborators, '|') c
)
SELECT staging.fn_clave(nombre) AS clave, count(DISTINCT nombre) AS grafias,
       string_agg(DISTINCT nombre, ' ‖ ') AS variantes, count(*) AS apariciones
  FROM org WHERE nombre IS NOT NULL
 GROUP BY 1 HAVING count(DISTINCT nombre) > 1
 ORDER BY apariciones DESC
 LIMIT 25;

-- 3) Condiciones con más de una grafía (p. ej. 'Covid19' / 'COVID-19' / 'covid 19').
WITH cond AS (
    SELECT staging.fn_texto(c) AS condicion
      FROM staging.ctg_crudo, string_to_table(conditions, '|') c
)
SELECT staging.fn_clave(condicion) AS clave, count(DISTINCT condicion) AS grafias,
       string_agg(DISTINCT condicion, ' ‖ ') AS variantes, count(*) AS apariciones
  FROM cond
 GROUP BY 1 HAVING count(DISTINCT condicion) > 1
 ORDER BY apariciones DESC
 LIMIT 25;

-- Resumen: cuántas categorías distintas hay antes y después de unificar grafías.
WITH cond AS (SELECT staging.fn_texto(c) AS v FROM staging.ctg_crudo, string_to_table(conditions, '|') c),
     org  AS (SELECT sponsor AS v FROM staging.ctg_crudo
              UNION ALL SELECT staging.fn_texto(c) FROM staging.ctg_crudo, string_to_table(collaborators, '|') c)
SELECT 'condiciones' AS atributo, count(DISTINCT v) AS grafias_distintas,
       count(DISTINCT staging.fn_clave(v)) AS tras_unificar FROM cond
UNION ALL
SELECT 'organizaciones', count(DISTINCT v), count(DISTINCT staging.fn_clave(v)) FROM org WHERE v IS NOT NULL;

-- 4) Elementos repetidos DENTRO de una misma celda de lista
--    (la misma condición, identificador o sede escrita dos veces).
WITH listas AS (
    SELECT nct_number, 'conditions' AS columna, conditions AS celda, '|' AS sep FROM staging.ctg_crudo UNION ALL
    SELECT nct_number, 'interventions', interventions, '|' FROM staging.ctg_crudo UNION ALL
    SELECT nct_number, 'collaborators', collaborators, '|' FROM staging.ctg_crudo UNION ALL
    SELECT nct_number, 'other_ids',     other_ids,     '|' FROM staging.ctg_crudo UNION ALL
    SELECT nct_number, 'locations',     locations,     '|' FROM staging.ctg_crudo
), elementos AS (
    SELECT columna, nct_number, e
      FROM listas, string_to_table(celda, sep) e
     WHERE celda IS NOT NULL
)
SELECT columna,
       count(DISTINCT nct_number) FILTER (WHERE rep > 1) AS estudios_con_repetidos,
       sum(rep - 1)                                       AS elementos_sobrantes
  FROM (SELECT columna, nct_number, e, count(*) AS rep
          FROM elementos GROUP BY columna, nct_number, e) r
 GROUP BY columna
 ORDER BY columna;
