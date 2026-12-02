-- =====================================================================
-- A5 · ¿Dónde se investiga? Estudios por entidad federativa
-- Atributos enriquecidos: estudios por millón de habitantes (Censo 2020) y
-- cociente de localización = (% de estudios) / (% de población): > 1 indica
-- más investigación de la que le "tocaría" por su población.
-- Técnicas: RANK, participación con SUM() OVER (), acumulado con ventana
-- ordenada, NTILE(4) para cuartiles de intensidad.
-- Un estudio con sedes en varias entidades cuenta en cada una.
-- =====================================================================
WITH ent AS (
    SELECT clave, entidad, poblacion_2020, estudios, sedes
      FROM analisis.mv_resumen_entidad
     WHERE clave <> '00'
), tot AS (
    SELECT (SELECT count(DISTINCT nct_id) FROM analisis.v_sede_mexico) AS estudios_mx,
           (SELECT sum(poblacion_2020) FROM ent)                        AS poblacion
)
SELECT rank() OVER (ORDER BY e.estudios DESC)                                   AS posicion,
       e.entidad,
       e.estudios,
       round(100.0 * e.estudios / t.estudios_mx, 1)                            AS pct_estudios_mx,
       round(100.0 * e.poblacion_2020 / t.poblacion, 1)                        AS pct_poblacion,
       round(1e6 * e.estudios / e.poblacion_2020, 1)                           AS estudios_por_millon,
       round((1.0 * e.estudios / t.estudios_mx) / (1.0 * e.poblacion_2020 / t.poblacion), 2)
                                                                               AS cociente_localizacion,
       ntile(4) OVER (ORDER BY 1.0 * e.estudios / e.poblacion_2020 DESC)       AS cuartil_intensidad,
       e.sedes AS sedes_distintas
  FROM ent e CROSS JOIN tot t
 ORDER BY e.estudios DESC;

-- Concentración: ¿cuántos estudios con sede en México pasan por CDMX,
-- Jalisco o Nuevo León, y cuántos tienen sedes SOLO fuera de esas tres?
SELECT count(DISTINCT nct_id)                                                    AS estudios_con_sede_mx,
       count(DISTINCT nct_id) FILTER (WHERE clave_entidad IN ('09', '14', '19')) AS en_cdmx_jal_nl,
       round(100.0 * count(DISTINCT nct_id) FILTER (WHERE clave_entidad IN ('09', '14', '19'))
             / count(DISTINCT nct_id), 1)                                         AS pct_en_cdmx_jal_nl,
       count(DISTINCT nct_id) FILTER (WHERE clave_entidad = '09')                AS en_cdmx,
       round(100.0 * count(DISTINCT nct_id) FILTER (WHERE clave_entidad = '09')
             / count(DISTINCT nct_id), 1)                                         AS pct_en_cdmx
  FROM analisis.v_sede_mexico;
