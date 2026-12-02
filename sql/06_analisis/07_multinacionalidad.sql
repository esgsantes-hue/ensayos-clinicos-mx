-- =====================================================================
-- A7 · El papel de México en estudios multinacionales
-- Atributos enriquecidos: número de países por estudio, % de sedes en
-- México y "rol de México" (categoría derivada de ese porcentaje).
-- Técnicas: CASE para enriquecer, percentile_cont (mediana), agregados
-- con FILTER y participación con SUM() OVER (PARTITION BY sector).
-- =====================================================================

-- 1) Perfil por sector.
SELECT sector,
       count(*)                                                       AS estudios,
       round(100.0 * avg(multinacional::int), 1)                      AS pct_multinacionales,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY paises)            AS mediana_paises,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY sedes_total)       AS mediana_sedes,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY sedes_mexico)      AS mediana_sedes_mexico,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY pct_sedes_mexico)  AS mediana_pct_sedes_mexico
  FROM analisis.v_estudio
 GROUP BY sector
 ORDER BY sector;

-- 2) Rol de México en cada estudio, por sector.
WITH r AS (
    SELECT sector,
           CASE WHEN paises = 1 AND sedes_mexico = sedes_total THEN '1. Solo México'
                WHEN pct_sedes_mexico >= 50 THEN '2. México mayoritario (>=50% de sedes)'
                WHEN pct_sedes_mexico >= 10 THEN '3. Participación media (10-49%)'
                ELSE '4. Participación menor (<10% de sedes)' END AS rol_mexico
      FROM analisis.v_estudio
)
SELECT sector, rol_mexico, count(*) AS estudios,
       round(100.0 * count(*) / sum(count(*)) OVER (PARTITION BY sector), 1) AS pct_sector
  FROM r
 GROUP BY sector, rol_mexico
 ORDER BY sector, rol_mexico;

-- 3) Países con los que México comparte más estudios (socios de investigación).
SELECT p.nombre AS pais, count(DISTINCT es.nct_id) AS estudios_compartidos,
       round(100.0 * count(DISTINCT es.nct_id) / (SELECT count(*) FROM ensayos.estudio), 1) AS pct_estudios
  FROM ensayos.estudio_sede es
  JOIN ensayos.sede s USING (sede_id)
  JOIN ensayos.pais p USING (pais_id)
 WHERE p.nombre NOT IN ('Mexico', '(No especificado)')
 GROUP BY p.nombre
 ORDER BY estudios_compartidos DESC
 LIMIT 10;
