-- =====================================================================
-- A4 · ¿Quién financia? Concentración de patrocinadores
-- Técnicas: RANK, participación acumulada (curva de Pareto) con SUM ...
-- OVER (ORDER BY), ROW_NUMBER por clase (top 3 de cada sector) e índices
-- de concentración CR4, CR10 y Herfindahl-Hirschman (HHI = Σ s_i²).
-- =====================================================================

-- 1) Los 15 patrocinadores principales y su participación acumulada.
WITH p AS (
    SELECT o.nombre AS patrocinador, coalesce(o.clase_codigo, 'UNKNOWN') AS clase,
           count(*) AS estudios
      FROM ensayos.estudio e JOIN ensayos.organizacion o ON o.organizacion_id = e.patrocinador_id
     GROUP BY o.nombre, o.clase_codigo
)
SELECT rank() OVER (ORDER BY estudios DESC)                                  AS posicion,
       patrocinador, clase, estudios,
       round(100.0 * estudios / sum(estudios) OVER (), 2)                    AS pct,
       round(100.0 * sum(estudios) OVER (ORDER BY estudios DESC, patrocinador
                                         ROWS UNBOUNDED PRECEDING)
             / sum(estudios) OVER (), 1)                                     AS pct_acumulado
  FROM p
 ORDER BY estudios DESC, patrocinador
 LIMIT 15;

-- 2) Top 3 patrocinadores de cada clase (sector).
WITH p AS (
    SELECT coalesce(o.clase_codigo, 'UNKNOWN') AS clase, o.nombre AS patrocinador, count(*) AS estudios
      FROM ensayos.estudio e JOIN ensayos.organizacion o ON o.organizacion_id = e.patrocinador_id
     GROUP BY 1, 2
)
SELECT clase, n AS posicion, patrocinador, estudios
  FROM (SELECT p.*, row_number() OVER (PARTITION BY clase ORDER BY estudios DESC, patrocinador) AS n FROM p) x
 WHERE n <= 3 AND clase IN ('INDUSTRY', 'OTHER', 'OTHER_GOV', 'NETWORK')
 ORDER BY clase, n;

-- 3) Índices de concentración del mercado de patrocinio.
WITH p AS (
    SELECT patrocinador_id, count(*) AS estudios FROM ensayos.estudio GROUP BY 1
), s AS (
    SELECT estudios, 100.0 * estudios / sum(estudios) OVER () AS cuota,
           row_number() OVER (ORDER BY estudios DESC) AS n
      FROM p
)
SELECT count(*)                                AS patrocinadores,
       round(sum(cuota) FILTER (WHERE n <= 4), 1)  AS cr4_pct,
       round(sum(cuota) FILTER (WHERE n <= 10), 1) AS cr10_pct,
       round(sum(cuota ^ 2))                   AS hhi,
       count(*) FILTER (WHERE estudios = 1)    AS patrocinadores_con_un_solo_estudio
  FROM s;
