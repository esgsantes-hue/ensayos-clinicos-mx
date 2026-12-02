-- =====================================================================
-- A11 · El efecto COVID-19
-- Pregunta: ¿cuánto pesó la pandemia en la investigación con sede en México?
-- Técnicas: participación anual con ventanas, LAG, conteo de estudios por
-- sector y fase dentro del área COVID-19.
-- =====================================================================

-- 1) Peso de COVID-19 entre los estudios que iniciaron cada año.
WITH c AS (
    SELECT v.anio_inicio AS anio,
           count(DISTINCT v.nct_id) AS estudios,
           count(DISTINCT v.nct_id) FILTER (WHERE a.area = 'COVID-19') AS covid
      FROM analisis.v_estudio v
      LEFT JOIN analisis.v_estudio_area a USING (nct_id)
     WHERE v.anio_inicio BETWEEN 2018 AND 2025
     GROUP BY v.anio_inicio
)
SELECT anio, estudios, covid,
       round(100.0 * covid / estudios, 1)                                AS pct_covid,
       estudios - covid                                                  AS no_covid,
       (estudios - covid) - lag(estudios - covid) OVER (ORDER BY anio)   AS cambio_no_covid
  FROM c
 ORDER BY anio;

-- 2) ¿Quién investigó COVID-19 y en qué fases?
SELECT v.sector, coalesce(v.fase_mayor, 'Sin fase') AS fase_mayor, count(DISTINCT v.nct_id) AS estudios
  FROM analisis.v_estudio v
  JOIN analisis.v_estudio_area a USING (nct_id)
 WHERE a.area = 'COVID-19'
 GROUP BY 1, 2
 ORDER BY 1, 3 DESC;
