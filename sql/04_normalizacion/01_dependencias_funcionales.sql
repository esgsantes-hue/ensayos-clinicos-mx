-- =====================================================================
-- 01_dependencias_funcionales.sql                  Etapa 3 · Normalización
-- Verificación de las dependencias funcionales (DF) del esquema.
--
-- Criterio del curso (deck "Normalización", Def. 4.1 y Obs. 4.2):
--   r ⊨ X → Y  si para todo par de tuplas t1, t2:  t1[X] = t2[X] ⇒ t1[Y] = t2[Y].
--   Las dependencias se deciden con el NEGOCIO; los datos solo pueden
--   REFUTARLAS. Por eso cada DF de Σ viene de una regla de ClinicalTrials.gov
--   (definiciones de elementos de datos del registro) y aquí solo se
--   comprueba que la instancia no la contradiga. Las DF candidatas que los
--   datos refutan se documentan para justificar por qué NO están en Σ.
--
--   Para X → Y basta revisar la proyección π_XY: la definición solo usa
--   t[X] y t[Y] (Abiteboul, Hull y Vianu 1995, Def. 8.2.1, p. 163).
-- =====================================================================

-- ---------------------------------------------------------------------
-- Función de apoyo: cuenta los pares de tuplas que violan X → Y.
-- Sobre la proyección sin repetidos p = π_XY(r): dentro de cada grupo con
-- el mismo X, todas las tuplas difieren en Y, así que los pares que violan
-- son  Σ_grupos  n·(n-1)/2.   0 pares  <=>  r ⊨ X → Y.
-- Equivale a la consulta del curso:
--   SELECT ... FROM r a JOIN r b ON a.X = b.X AND a.Y <> b.Y AND a.id < b.id
-- ---------------------------------------------------------------------
-- p_origen: nombre de tabla o subconsulta con alias, p. ej.
--           '(SELECT * FROM staging.sede_mx_parseada WHERE cp IS NOT NULL) s'
DROP FUNCTION IF EXISTS staging.verificar_df(regclass, text[], text[]);
CREATE OR REPLACE FUNCTION staging.verificar_df(p_origen text, p_x text[], p_y text[])
RETURNS TABLE (dependencia text, valores_x bigint, valores_x_que_violan bigint, pares_que_violan numeric)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    x text := (SELECT string_agg(quote_ident(c), ', ') FROM unnest(p_x) c);
    y text := (SELECT string_agg(quote_ident(c), ', ') FROM unnest(p_y) c);
BEGIN
    RETURN QUERY EXECUTE format($q$
        WITH p  AS (SELECT DISTINCT %1$s, %2$s FROM %3$s),
             gx AS (SELECT %1$s, count(*) AS n FROM p GROUP BY %1$s)
        SELECT %4$L::text,
               (SELECT count(*) FROM gx),
               (SELECT count(*) FROM gx WHERE n > 1),
               (SELECT coalesce(sum(n * (n - 1) / 2), 0)::numeric FROM gx)
    $q$, x, y, p_origen, array_to_string(p_x, ' ') || ' → ' || array_to_string(p_y, ' '));
END;
$$;

-- ---------------------------------------------------------------------
-- A. Dependencias de Σ (reglas del negocio): 0 pares esperados
-- ---------------------------------------------------------------------
SELECT 'σ1  (clave del estudio)' AS id, * FROM staging.verificar_df('staging.estudio_limpio',
       ARRAY['nct_id'], ARRAY['titulo','acronimo','estatus','tipo_estudio','patrocinador','sexo',
                              'participantes','asignacion','modelo_intervencion','enmascaramiento',
                              'proposito_principal','modelo_observacional','perspectiva_temporal',
                              'fecha_inicio','fecha_fin_primaria','fecha_fin','fecha_registro',
                              'fecha_resultados','fecha_actualizacion'])
UNION ALL
SELECT 'σ2  (clase del patrocinador)', * FROM staging.verificar_df('staging.estudio_limpio',
       ARRAY['patrocinador'], ARRAY['clase_patrocinador'])
UNION ALL
SELECT 'σ3  (sede en México)', * FROM staging.verificar_df('staging.sede_mx_parseada',
       ARRAY['descripcion'], ARRAY['institucion','ciudad','clave_entidad','cp'])
UNION ALL
SELECT 'σ4  (entidad federativa)', * FROM staging.verificar_df('staging.ref_entidad',
       ARRAY['clave'], ARRAY['nombre','abreviatura','poblacion_2020'])
UNION ALL
SELECT 'σ5  (nombre de entidad)', * FROM staging.verificar_df('staging.ref_entidad',
       ARRAY['nombre'], ARRAY['clave'])
UNION ALL
SELECT 'σ6  (medida de resultado)', * FROM staging.verificar_df('staging.l_medida',
       ARRAY['nct_id','tipo','orden'], ARRAY['descripcion'])
UNION ALL
SELECT 'σ7  (documento)', * FROM staging.verificar_df('staging.l_documento',
       ARRAY['url'], ARRAY['nct_id','tipo','etiqueta'])
ORDER BY 1;

-- ---------------------------------------------------------------------
-- B. DF candidatas que los datos REFUTAN (por eso no están en Σ)
-- ---------------------------------------------------------------------
SELECT 'ρ1  el título no identifica al estudio' AS id, * FROM staging.verificar_df('staging.estudio_limpio',
       ARRAY['titulo'], ARRAY['nct_id'])
UNION ALL
SELECT 'ρ2  el acrónimo no identifica al estudio', * FROM staging.verificar_df(
       '(SELECT * FROM staging.estudio_limpio WHERE acronimo IS NOT NULL) a', ARRAY['acronimo'], ARRAY['nct_id'])
UNION ALL
SELECT 'ρ3  (estudio, nombre) no determina el tipo', * FROM staging.verificar_df('staging.l_intervencion',
       ARRAY['nct_id','nombre'], ARRAY['tipo'])
UNION ALL
SELECT 'ρ4  la ciudad no determina la entidad', * FROM staging.verificar_df(
       '(SELECT * FROM staging.sede_mx_parseada WHERE ciudad IS NOT NULL) s', ARRAY['ciudad'], ARRAY['clave_entidad'])
UNION ALL
SELECT 'ρ5  el CP no determina la ciudad', * FROM staging.verificar_df(
       '(SELECT * FROM staging.sede_mx_parseada WHERE cp IS NOT NULL) s', ARRAY['cp'], ARRAY['ciudad'])
UNION ALL
SELECT 'ρ6  el CP no determina la entidad (errores de captura)', * FROM staging.verificar_df(
       '(SELECT * FROM staging.sede_mx_parseada WHERE cp IS NOT NULL) s', ARRAY['cp'], ARRAY['clave_entidad'])
UNION ALL
SELECT 'ρ7  la institución no determina la ciudad', * FROM staging.verificar_df(
       '(SELECT * FROM staging.sede_mx_parseada WHERE institucion IS NOT NULL) s', ARRAY['institucion'], ARRAY['ciudad'])
UNION ALL
SELECT 'ρ8  el nombre del estado no determina el país', * FROM staging.verificar_df(
       $t$(SELECT pais, regexp_replace(descripcion, '^.*, ', '') AS estado
             FROM staging.l_sede
            WHERE descripcion ~* ', (distrito federal|federal district)$') s$t$, ARRAY['estado'], ARRAY['pais'])
UNION ALL
SELECT 'ρ9  el texto de una medida no fija su posición', * FROM staging.verificar_df('staging.l_medida',
       ARRAY['nct_id','tipo','descripcion'], ARRAY['orden'])
ORDER BY 1;

-- ---------------------------------------------------------------------
-- C. Ejemplos concretos de los pares que refutan (para el README)
-- ---------------------------------------------------------------------
-- ρ3: el mismo nombre de intervención con dos tipos en un estudio.
SELECT a.nct_id, a.nombre, a.tipo AS tipo_1, b.tipo AS tipo_2
  FROM staging.l_intervencion a
  JOIN staging.l_intervencion b
    ON a.nct_id = b.nct_id AND a.nombre = b.nombre AND a.tipo < b.tipo;

-- ρ4: ciudades homónimas en entidades distintas.
SELECT ciudad, string_agg(DISTINCT e.nombre, ' / ') AS entidades, count(*) AS sedes
  FROM staging.sede_mx_parseada s JOIN staging.ref_entidad e ON e.clave = s.clave_entidad
 WHERE ciudad IS NOT NULL
 GROUP BY ciudad
HAVING count(DISTINCT clave_entidad) > 1;

-- ρ8: "Distrito Federal" es un estado de México (hasta 2016) y de Brasil.
SELECT pais, count(*) AS sedes
  FROM staging.l_sede
 WHERE descripcion ~* ', (distrito federal|federal district)$'
 GROUP BY pais ORDER BY sedes DESC;
