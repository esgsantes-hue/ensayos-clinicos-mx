-- =====================================================================
-- A1 · Tendencia anual de nuevos estudios con sede en México
-- Pregunta: ¿cómo ha evolucionado el número de estudios que inician cada
-- año y qué parte financia la industria?
-- Técnicas: agregación con FILTER, funciones de ventana LAG (variación
-- interanual), AVG ... ROWS BETWEEN (promedio móvil de 3 años) y SUM
-- acumulado. Atributo enriquecido: año de inicio y sector (industria / no).
-- =====================================================================
WITH por_anio AS (
    SELECT anio_inicio                                     AS anio,
           count(*)                                        AS estudios,
           count(*) FILTER (WHERE sector = 'Industria')    AS industria,
           count(*) FILTER (WHERE sector = 'No industria') AS no_industria
      FROM analisis.v_estudio
     WHERE anio_inicio BETWEEN 2000 AND 2026
     GROUP BY anio_inicio
)
SELECT anio,
       estudios,
       industria,
       no_industria,
       round(100.0 * industria / estudios, 1)                                    AS pct_industria,
       round(avg(estudios) OVER (ORDER BY anio ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 1)
                                                                                 AS promedio_movil_3a,
       round(100.0 * (estudios - lag(estudios) OVER (ORDER BY anio))
             / NULLIF(lag(estudios) OVER (ORDER BY anio), 0), 1)                 AS var_pct_interanual,
       sum(estudios) OVER (ORDER BY anio)                                        AS acumulado
  FROM por_anio
 ORDER BY anio;
-- Nota: 2026 está incompleto (corte de datos: 2026-12-01) y los estudios
-- que inician en el futuro aún no se registran todos.
