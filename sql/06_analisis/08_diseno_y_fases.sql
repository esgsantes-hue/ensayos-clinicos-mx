-- =====================================================================
-- A8 · Diseño de los estudios intervencionales
-- Atributos enriquecidos: fase mayor del estudio, aleatorizado y doble
-- ciego o más (rigor metodológico).
-- Técnicas: tabla dinámica con FILTER, porcentajes con ventanas.
-- =====================================================================

-- 1) Fase mayor por sector (solo estudios intervencionales).
SELECT fase_mayor,
       count(*) FILTER (WHERE sector = 'Industria')    AS industria,
       count(*) FILTER (WHERE sector = 'No industria') AS no_industria,
       round(100.0 * count(*) FILTER (WHERE sector = 'Industria')
             / sum(count(*) FILTER (WHERE sector = 'Industria')) OVER (), 1)    AS pct_industria,
       round(100.0 * count(*) FILTER (WHERE sector = 'No industria')
             / sum(count(*) FILTER (WHERE sector = 'No industria')) OVER (), 1) AS pct_no_industria
  FROM analisis.v_estudio
 WHERE tipo_estudio_codigo = 'INTERVENTIONAL'
 GROUP BY fase_mayor
 ORDER BY CASE fase_mayor WHEN 'Fase 1 temprana' THEN 1 WHEN 'Fase 1' THEN 2 WHEN 'Fase 2' THEN 3
                          WHEN 'Fase 3' THEN 4 WHEN 'Fase 4' THEN 5 ELSE 6 END;

-- 2) Rigor del diseño por sector: aleatorización y cegamiento.
SELECT sector,
       count(*)                                                  AS intervencionales,
       round(100.0 * avg(aleatorizado::int), 1)                  AS pct_aleatorizados,
       round(100.0 * avg(doble_ciego_o_mas::int), 1)             AS pct_doble_ciego_o_mas,
       round(100.0 * avg((aleatorizado AND doble_ciego_o_mas)::int), 1) AS pct_ambos,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY participantes) AS mediana_participantes
  FROM analisis.v_estudio
 WHERE tipo_estudio_codigo = 'INTERVENTIONAL'
 GROUP BY sector
 ORDER BY sector;

-- 3) Tipos de intervención más frecuentes por sector.
SELECT ti.descripcion AS tipo_intervencion,
       count(DISTINCT ei.nct_id) FILTER (WHERE v.sector = 'Industria')    AS estudios_industria,
       count(DISTINCT ei.nct_id) FILTER (WHERE v.sector = 'No industria') AS estudios_no_industria
  FROM ensayos.estudio_intervencion ei
  JOIN ensayos.intervencion i USING (intervencion_id)
  JOIN ensayos.tipo_intervencion ti ON ti.codigo = i.tipo_codigo
  JOIN analisis.v_estudio v USING (nct_id)
 GROUP BY ti.descripcion
 ORDER BY count(DISTINCT ei.nct_id) DESC;
