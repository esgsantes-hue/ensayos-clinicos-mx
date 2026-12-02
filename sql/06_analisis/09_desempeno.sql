-- =====================================================================
-- A9 · Desempeño: terminación anticipada, duración y tamaño
-- Universo: estudios ya cerrados (COMPLETED, TERMINATED o WITHDRAWN).
-- Atributos enriquecidos: duración en meses, cuartil de tamaño (NTILE) y
-- "cerrado sin completarse" (TERMINATED o WITHDRAWN).
-- Técnicas: NTILE(4), percentile_cont, CUME_DIST, agregados con FILTER.
-- =====================================================================

-- 1) Tasa de cierre sin completarse por sector y fase mayor.
SELECT sector, fase_mayor,
       count(*)                                                                      AS cerrados,
       count(*) FILTER (WHERE estatus_codigo IN ('TERMINATED', 'WITHDRAWN'))         AS sin_completar,
       round(100.0 * count(*) FILTER (WHERE estatus_codigo IN ('TERMINATED', 'WITHDRAWN'))
             / count(*), 1)                                                          AS pct_sin_completar,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY duracion_meses)
           FILTER (WHERE estatus_codigo = 'COMPLETED')                               AS mediana_meses_completados
  FROM analisis.v_estudio
 WHERE estatus_codigo IN ('COMPLETED', 'TERMINATED', 'WITHDRAWN')
   AND tipo_estudio_codigo = 'INTERVENTIONAL'
   AND fase_mayor IN ('Fase 1', 'Fase 2', 'Fase 3', 'Fase 4')
 GROUP BY sector, fase_mayor
 ORDER BY sector, fase_mayor;

-- 2) ¿Los estudios grandes se terminan menos? Cuartiles de participantes.
WITH c AS (
    SELECT *, ntile(4) OVER (ORDER BY participantes) AS cuartil
      FROM analisis.v_estudio
     WHERE estatus_codigo IN ('COMPLETED', 'TERMINATED')
       AND tipo_estudio_codigo = 'INTERVENTIONAL'
       AND participantes IS NOT NULL
)
SELECT cuartil,
       min(participantes) AS desde, max(participantes) AS hasta,
       count(*) AS estudios,
       round(100.0 * avg((estatus_codigo = 'TERMINATED')::int), 1) AS pct_terminados
  FROM c
 GROUP BY cuartil
 ORDER BY cuartil;

-- 3) Distribución acumulada de la duración (CUME_DIST): ¿qué fracción de
--    los estudios completados dura a lo más 12, 24, 36 y 60 meses?
WITH d AS (
    SELECT duracion_meses, cume_dist() OVER (ORDER BY duracion_meses) AS fraccion
      FROM analisis.v_estudio
     WHERE estatus_codigo = 'COMPLETED' AND duracion_meses IS NOT NULL
)
SELECT umbral AS meses, round((100 * max(fraccion))::numeric, 1) AS pct_estudios_que_duran_a_lo_mas
  FROM (VALUES (12), (24), (36), (60)) u (umbral)
  JOIN d ON d.duracion_meses <= u.umbral
 GROUP BY umbral
 ORDER BY umbral;
