-- =====================================================================
-- A2 · ¿Qué se investiga? Áreas terapéuticas por periodo
-- Atributo enriquecido: área terapéutica (analisis.fn_area_terapeutica,
-- reglas sobre el nombre de la condición) y periodo de inicio.
-- Técnicas: DENSE_RANK por periodo, participación con SUM() OVER
-- (PARTITION BY periodo) y cambio de posición con LAG por área.
-- Un estudio con condiciones de dos áreas cuenta en ambas.
-- =====================================================================
WITH base AS (
    SELECT DISTINCT a.area, v.nct_id,
           CASE WHEN v.anio_inicio < 2010 THEN '2000-2009'
                WHEN v.anio_inicio < 2020 THEN '2010-2019'
                ELSE '2020-2026' END AS periodo
      FROM analisis.v_estudio_area a
      JOIN analisis.v_estudio v USING (nct_id)
     WHERE v.anio_inicio >= 2000 AND a.area <> 'Otras'
), agg AS (
    SELECT periodo, area, count(*) AS estudios
      FROM base GROUP BY periodo, area
), rk AS (
    SELECT periodo, area, estudios,
           round(100.0 * estudios / sum(estudios) OVER (PARTITION BY periodo), 1) AS pct_periodo,
           dense_rank() OVER (PARTITION BY periodo ORDER BY estudios DESC)        AS posicion
      FROM agg
)
SELECT periodo, posicion, area, estudios, pct_periodo,
       lag(posicion) OVER (PARTITION BY area ORDER BY periodo) - posicion AS cambio_posicion
  FROM rk
 WHERE posicion <= 10
 ORDER BY periodo, posicion;
