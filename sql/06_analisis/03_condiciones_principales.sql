-- =====================================================================
-- A3 · Las 3 condiciones más estudiadas dentro de cada área terapéutica
-- Técnica: ROW_NUMBER() OVER (PARTITION BY area ...) para el "top N por
-- grupo", con desempate alfabético; participación dentro del área.
-- =====================================================================
WITH cond AS (
    SELECT analisis.fn_area_terapeutica(c.nombre) AS area,
           c.nombre                               AS condicion,
           count(DISTINCT ec.nct_id)              AS estudios
      FROM ensayos.estudio_condicion ec
      JOIN ensayos.condicion c USING (condicion_id)
     GROUP BY 1, 2
), rk AS (
    SELECT area, condicion, estudios,
           row_number() OVER (PARTITION BY area ORDER BY estudios DESC, condicion) AS n,
           round(100.0 * estudios / sum(estudios) OVER (PARTITION BY area), 1)     AS pct_area
      FROM cond
)
SELECT area, n AS posicion, condicion, estudios, pct_area
  FROM rk
 WHERE n <= 3 AND area NOT IN ('Otras')
 ORDER BY sum(estudios) OVER (PARTITION BY area) DESC, area, n;
