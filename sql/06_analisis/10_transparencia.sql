-- =====================================================================
-- A10 · Transparencia: registro prospectivo y publicación de resultados
-- Atributos enriquecidos:
--   registro_prospectivo  = registrado a más tardar 30 días después de
--                           iniciar (lo que exigen el ICMJE y la OMS);
--   publica_resultados    = tiene fecha de resultados en ClinicalTrials.gov.
-- Universo para resultados ("elegibles"): intervencionales de fase 2 a 4,
-- COMPLETED o TERMINATED, con fin primario hasta 2025-12-01, es decir, al
-- menos 12 meses antes del corte. Se usa como referencia el plazo de 12
-- meses de la ley FDAAA 801 de EE. UU. y la recomendación de la OMS; no
-- todos los estudios están legalmente obligados a publicar en este registro.
-- Técnicas: promedio móvil con ventana, RANK sobre tasas, percentiles.
-- =====================================================================

-- 1) Registro prospectivo por periodo y sector, con promedio móvil.
WITH a AS (
    SELECT anio_inicio AS anio, sector,
           round(100.0 * avg(registro_prospectivo::int), 1) AS pct_prospectivo,
           count(*) AS estudios
      FROM analisis.v_estudio
     WHERE anio_inicio BETWEEN 2005 AND 2025 AND registro_prospectivo IS NOT NULL
     GROUP BY anio_inicio, sector
)
SELECT anio, sector, estudios, pct_prospectivo,
       round(avg(pct_prospectivo) OVER (PARTITION BY sector ORDER BY anio
                                        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 1) AS promedio_movil_3a
  FROM a
 ORDER BY sector, anio;

-- 2) Publicación de resultados por sector y tiempo de publicación.
WITH u AS (
    SELECT *
      FROM analisis.v_estudio
     WHERE tipo_estudio_codigo = 'INTERVENTIONAL'
       AND estatus_codigo IN ('COMPLETED', 'TERMINATED')
       AND fase_mayor IN ('Fase 2', 'Fase 3', 'Fase 4')
       AND fecha_fin_primaria <= DATE '2025-12-01'
)
SELECT sector,
       count(*)                                               AS estudios_elegibles,
       count(*) FILTER (WHERE tiene_resultados)               AS con_resultados,
       round(100.0 * avg(tiene_resultados::int), 1)           AS pct_con_resultados,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY dias_fin_a_resultados)
           FILTER (WHERE tiene_resultados)                    AS mediana_dias_a_resultados,
       round(100.0 * avg((dias_fin_a_resultados <= 365)::int) FILTER (WHERE tiene_resultados), 1)
                                                              AS pct_en_12_meses_de_los_que_publican
  FROM u
 GROUP BY sector
 ORDER BY sector;

-- 3) Patrocinadores con al menos 15 estudios elegibles: ranking por tasa
--    de publicación de resultados.
WITH u AS (
    SELECT patrocinador, sector, tiene_resultados
      FROM analisis.v_estudio
     WHERE tipo_estudio_codigo = 'INTERVENTIONAL'
       AND estatus_codigo IN ('COMPLETED', 'TERMINATED')
       AND fase_mayor IN ('Fase 2', 'Fase 3', 'Fase 4')
       AND fecha_fin_primaria <= DATE '2025-12-01'
), p AS (
    SELECT patrocinador, sector, count(*) AS estudios,
           round(100.0 * avg(tiene_resultados::int), 1) AS pct_con_resultados
      FROM u GROUP BY patrocinador, sector HAVING count(*) >= 15
)
SELECT rank() OVER (ORDER BY pct_con_resultados DESC) AS posicion, patrocinador, sector,
       estudios, pct_con_resultados
  FROM p
 ORDER BY pct_con_resultados DESC, estudios DESC;
