-- =====================================================================
-- 02_dependencias_multivaluadas.sql                Etapa 3 · Normalización
-- Dependencias multivaluadas (DMV) y por qué el esquema debe llegar a 4NF.
--
-- Definición (deck "Normalización", Def. 9.1; Abiteboul, Hull y Vianu
-- 1995, Def. 8.3.2, p. 170): r ⊨ X ↠ Y si para cada par t1, t2 iguales en
-- X existe t3 en r con t3[XY] = t1[XY] y t3[W] = t2[W], W = U − XY.
-- Teorema de Fagin (deck, Teorema 9.6): r ⊨ X ↠ Y  <=>  r = π_XY(r) ⋈ π_XW(r).
--
-- Regla del negocio (definiciones de ClinicalTrials.gov): las condiciones,
-- intervenciones, sedes, colaboradores, fases, grupos de edad, roles
-- enmascarados, otros identificadores, medidas de resultado y documentos
-- son LISTAS INDEPENDIENTES de cada estudio: el registro no asocia una
-- condición con una sede ni una fase con una medida. Por lo tanto, en la
-- relación universal en 1NF (un valor por celda) vale, para cada lista L,
--                         nct_id ↠ L
-- y nct_id NO es superclave de esa relación: viola 4NF.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. ¿Qué tan grande sería la relación universal en 1NF?
--    Atomizar todas las listas en una sola tabla obliga a combinar cada
--    elemento de cada lista con todos los de las demás (producto por
--    estudio). Se calcula sin materializarla: Σ_estudios Π_listas max(1, |L|).
-- ---------------------------------------------------------------------
WITH n AS (
    SELECT e.nct_id,
           greatest(1, coalesce(c.n, 0)) AS c, greatest(1, coalesce(i.n, 0)) AS i,
           greatest(1, coalesce(o.n, 0)) AS o, greatest(1, coalesce(f.n, 0)) AS f,
           greatest(1, coalesce(g.n, 0)) AS g, greatest(1, coalesce(r.n, 0)) AS r,
           greatest(1, coalesce(d.n, 0)) AS d, greatest(1, coalesce(m.n, 0)) AS m,
           greatest(1, coalesce(k.n, 0)) AS k, greatest(1, coalesce(s.n, 0)) AS s
      FROM staging.estudio_limpio e
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_condicion       GROUP BY 1) c USING (nct_id)
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_intervencion    GROUP BY 1) i USING (nct_id)
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_colaborador     GROUP BY 1) o USING (nct_id)
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_fase            GROUP BY 1) f USING (nct_id)
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_grupo_edad      GROUP BY 1) g USING (nct_id)
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_rol_enmascarado GROUP BY 1) r USING (nct_id)
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_otro_id         GROUP BY 1) d USING (nct_id)
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_medida          GROUP BY 1) m USING (nct_id)
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_documento       GROUP BY 1) k USING (nct_id)
      LEFT JOIN (SELECT nct_id, count(*) AS n FROM staging.l_sede            GROUP BY 1) s USING (nct_id)
)
SELECT to_char(sum(c::numeric * i * o * f * g * r * d * m * k * s), '9.99EEEE')
           AS filas_relacion_universal_1nf,
       (SELECT count(*) FROM staging.estudio_limpio)
     + (SELECT count(*) FROM staging.l_condicion)    + (SELECT count(*) FROM staging.l_intervencion)
     + (SELECT count(*) FROM staging.l_colaborador)  + (SELECT count(*) FROM staging.l_fase)
     + (SELECT count(*) FROM staging.l_grupo_edad)   + (SELECT count(*) FROM staging.l_rol_enmascarado)
     + (SELECT count(*) FROM staging.l_otro_id)      + (SELECT count(*) FROM staging.l_medida)
     + (SELECT count(*) FROM staging.l_documento)    + (SELECT count(*) FROM staging.l_sede)
           AS filas_tras_cortes_de_fagin,
       to_char(max(c::numeric * i * o * f * g * r * d * m * k * s), '9.99EEEE') AS filas_del_peor_estudio,
       (SELECT nct_id FROM n ORDER BY c::numeric * i * o * f * g * r * d * m * k * s DESC LIMIT 1) AS peor_estudio
  FROM n;

-- ---------------------------------------------------------------------
-- 2. Un ejemplo real, al estilo de las láminas (Sofía / restaurantes):
--    NCT04467840 "Opaganib ... in COVID-19 Pneumonia": 2 condiciones,
--    2 sedes en México y 2 fases -> 2·2·2 = 8 filas en 1NF.
-- ---------------------------------------------------------------------
CREATE TEMP TABLE ej_universal AS
SELECT c.nct_id, c.condicion, s.descripcion AS sede, f.fase
  FROM staging.l_condicion c
  JOIN staging.l_sede s ON s.nct_id = c.nct_id AND s.pais = 'Mexico'
  JOIN staging.l_fase f ON f.nct_id = c.nct_id
 WHERE c.nct_id = 'NCT04467840';

SELECT * FROM ej_universal ORDER BY condicion, sede, fase;

-- Comprobación de nct_id ↠ condicion con la consulta del curso: para cada
-- par de filas del mismo estudio, la fila "cruzada" (condición de t1, resto
-- de t2) debe existir. 0 filas = la DMV se cumple.
SELECT t1.nct_id, t1.condicion, t2.sede, t2.fase
  FROM ej_universal t1 JOIN ej_universal t2 ON t2.nct_id = t1.nct_id
EXCEPT
SELECT nct_id, condicion, sede, fase FROM ej_universal;

-- Corte de Fagin (Teorema 9.6): tres tablas de 2 filas cada una (6 filas
-- en total, contra 8) y su unión natural reconstruye exactamente las 8.
SELECT count(*) AS filas_reconstruidas,
       (SELECT count(*) FROM (
            SELECT c.nct_id, c.condicion, s.sede, f.fase
              FROM (SELECT DISTINCT nct_id, condicion FROM ej_universal) c
              JOIN (SELECT DISTINCT nct_id, sede      FROM ej_universal) s USING (nct_id)
              JOIN (SELECT DISTINCT nct_id, fase      FROM ej_universal) f USING (nct_id)
            EXCEPT SELECT * FROM ej_universal) x) AS filas_inventadas
  FROM (SELECT DISTINCT nct_id, condicion FROM ej_universal) c
  JOIN (SELECT DISTINCT nct_id, sede      FROM ej_universal) s USING (nct_id)
  JOIN (SELECT DISTINCT nct_id, fase      FROM ej_universal) f USING (nct_id);

-- ---------------------------------------------------------------------
-- 3. La misma prueba sobre TODO el conjunto de datos, atomizando dos
--    columnas del CSV original (Conditions y Locations de México) en la
--    misma fila, como lo haría una conversión ingenua a 1NF.
-- ---------------------------------------------------------------------
CREATE TEMP TABLE r_cond_sede AS
SELECT DISTINCT c.nct_id, c.condicion, s.descripcion AS sede
  FROM staging.l_condicion c
  JOIN staging.l_sede s ON s.nct_id = c.nct_id AND s.pais = 'Mexico';

SELECT count(*) AS filas_en_1nf,
       (SELECT count(*) FROM (SELECT DISTINCT nct_id, condicion FROM r_cond_sede) a) AS filas_proyeccion_condicion,
       (SELECT count(*) FROM (SELECT DISTINCT nct_id, sede      FROM r_cond_sede) b) AS filas_proyeccion_sede
  FROM r_cond_sede;

-- nct_id ↠ condicion en las 5 884 historias (0 filas = se cumple).
SELECT count(*) AS filas_cruzadas_faltantes FROM (
    SELECT t1.nct_id, t1.condicion, t2.sede
      FROM r_cond_sede t1 JOIN r_cond_sede t2 ON t2.nct_id = t1.nct_id
    EXCEPT
    SELECT nct_id, condicion, sede FROM r_cond_sede) x;

-- ---------------------------------------------------------------------
-- 4. Contraejemplos: grupos de atributos que NO son independientes y por
--    eso deben quedarse juntos en la misma tabla.
-- ---------------------------------------------------------------------
-- 4a. nct_id ↠ tipo NO vale en las intervenciones: el tipo va pegado a su
--     nombre ("DRUG: Opaganib", "OTHER: Placebo"). Cruzarlos inventa filas.
SELECT count(*) AS filas_inventadas_si_se_separa_tipo_de_nombre FROM (
    SELECT t1.nct_id, t1.tipo, t2.nombre
      FROM staging.l_intervencion t1 JOIN staging.l_intervencion t2 ON t2.nct_id = t1.nct_id
    EXCEPT
    SELECT nct_id, tipo, nombre FROM staging.l_intervencion) x;

-- 4b. nct_id ↠ ciudad NO vale en las sedes: institución, ciudad y CP
--     describen a la MISMA sede.
CREATE TEMP TABLE r_sede_mx AS
SELECT DISTINCT s.nct_id, p.institucion, p.ciudad, p.clave_entidad
  FROM staging.l_sede s JOIN staging.sede_mx_parseada p USING (descripcion)
 WHERE s.pais = 'Mexico';

SELECT count(*) AS filas_inventadas_si_se_separa_ciudad_de_institucion FROM (
    SELECT t1.nct_id, t1.institucion, t2.ciudad, t2.clave_entidad
      FROM r_sede_mx t1 JOIN r_sede_mx t2 ON t2.nct_id = t1.nct_id
    EXCEPT
    SELECT nct_id, institucion, ciudad, clave_entidad FROM r_sede_mx) x;

-- ---------------------------------------------------------------------
-- 5. Toda DF implica una DMV (regla FMVD1 de conversión; deck Prop. 9.4):
--    nct_id → titulo  ⟹  nct_id ↠ titulo. Esa DMV no obliga a nada nuevo:
--    su lado izquierdo ya es superclave de la tabla estudio.
-- ---------------------------------------------------------------------
SELECT count(*) AS filas_cruzadas_faltantes_titulo FROM (
    SELECT t1.nct_id, t1.titulo, t2.condicion
      FROM (SELECT e.nct_id, e.titulo, c.condicion
              FROM staging.estudio_limpio e JOIN staging.l_condicion c USING (nct_id)) t1
      JOIN (SELECT e.nct_id, e.titulo, c.condicion
              FROM staging.estudio_limpio e JOIN staging.l_condicion c USING (nct_id)) t2
        ON t2.nct_id = t1.nct_id
    EXCEPT
    SELECT e.nct_id, e.titulo, c.condicion
      FROM staging.estudio_limpio e JOIN staging.l_condicion c USING (nct_id)) x;

DROP TABLE ej_universal, r_cond_sede, r_sede_mx;
