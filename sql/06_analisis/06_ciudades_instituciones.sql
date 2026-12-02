-- =====================================================================
-- A6 · Ciudades e instituciones mexicanas
-- Atributo enriquecido: sede "anonimizada" (el patrocinador publica
-- "Research Site", "Investigational Site Number 484001", ...), que impide
-- saber en qué institución se hizo el estudio.
-- Técnicas: participación con ventanas, ROW_NUMBER por entidad,
-- agrupación por clave normalizada de la institución.
-- =====================================================================

-- 1) Las 12 ciudades con más estudios y su participación acumulada.
WITH c AS (
    SELECT ciudad, entidad, count(DISTINCT nct_id) AS estudios
      FROM analisis.v_sede_mexico
     WHERE ciudad <> '(no especificada)'
     GROUP BY ciudad, entidad
)
SELECT rank() OVER (ORDER BY estudios DESC) AS posicion, ciudad, entidad, estudios,
       round(100.0 * estudios / (SELECT count(DISTINCT nct_id) FROM analisis.v_sede_mexico), 1)
           AS pct_estudios_mx
  FROM c
 ORDER BY estudios DESC
 LIMIT 12;

-- 2) ¿Qué tanto anonimizan las sedes la industria y los demás?
SELECT v.sector,
       count(*)                                          AS participaciones_sede_mx,
       count(*) FILTER (WHERE s.anonimizada)             AS anonimizadas,
       round(100.0 * count(*) FILTER (WHERE s.anonimizada) / count(*), 1) AS pct_anonimizadas
  FROM analisis.v_sede_mexico s
  JOIN analisis.v_estudio v USING (nct_id)
 GROUP BY v.sector
 ORDER BY v.sector;

-- 3) Instituciones identificadas con más estudios (variantes de escritura
--    agrupadas por clave normalizada; se muestra la grafía más frecuente).
WITH i AS (
    SELECT staging.fn_clave(institucion) AS clave, institucion, entidad, nct_id
      FROM analisis.v_sede_mexico
     WHERE NOT anonimizada
), g AS (
    SELECT clave,
           mode() WITHIN GROUP (ORDER BY institucion) AS institucion,
           mode() WITHIN GROUP (ORDER BY entidad)     AS entidad,
           count(DISTINCT nct_id)                     AS estudios
      FROM i GROUP BY clave
)
SELECT row_number() OVER (ORDER BY estudios DESC, institucion) AS posicion,
       institucion, entidad, estudios
  FROM g
 ORDER BY estudios DESC, institucion
 LIMIT 15;
