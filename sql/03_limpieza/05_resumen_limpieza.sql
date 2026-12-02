-- =====================================================================
-- 05_resumen_limpieza.sql                      Etapa 2 · Limpieza (SQL)
-- Tablero de control: qué cambió con la limpieza. Sus resultados se
-- documentan en el README (sección "Limpieza").
-- =====================================================================

-- 1) Filas por tabla limpia (staging) frente al CSV original.
SELECT tabla, filas FROM (
    SELECT 1 AS n, 'ctg_crudo (CSV original)' AS tabla, count(*) AS filas FROM staging.ctg_crudo
    UNION ALL SELECT 2,  'estudio_limpio',    count(*) FROM staging.estudio_limpio
    UNION ALL SELECT 3,  'l_condicion',       count(*) FROM staging.l_condicion
    UNION ALL SELECT 4,  'l_intervencion',    count(*) FROM staging.l_intervencion
    UNION ALL SELECT 5,  'l_colaborador',     count(*) FROM staging.l_colaborador
    UNION ALL SELECT 6,  'l_fase',            count(*) FROM staging.l_fase
    UNION ALL SELECT 7,  'l_grupo_edad',      count(*) FROM staging.l_grupo_edad
    UNION ALL SELECT 8,  'l_rol_enmascarado', count(*) FROM staging.l_rol_enmascarado
    UNION ALL SELECT 9,  'l_otro_id',         count(*) FROM staging.l_otro_id
    UNION ALL SELECT 10, 'l_medida',          count(*) FROM staging.l_medida
    UNION ALL SELECT 11, 'l_documento',       count(*) FROM staging.l_documento
    UNION ALL SELECT 12, 'l_sede',            count(*) FROM staging.l_sede
    UNION ALL SELECT 13, 'sede_mx_parseada',  count(*) FROM staging.sede_mx_parseada
) t ORDER BY n;

-- 2) Grafías unificadas (duplicados categóricos resueltos).
SELECT 'condiciones'    AS atributo, count(*) AS grafias, count(DISTINCT canonico) AS canonicas,
       count(*) - count(DISTINCT canonico) AS unificadas FROM staging.condicion_variante
UNION ALL
SELECT 'intervenciones', count(*), count(DISTINCT (tipo, canonico)),
       count(*) - count(DISTINCT (tipo, canonico)) FROM staging.intervencion_variante
UNION ALL
SELECT 'organizaciones', count(*), count(DISTINCT canonico),
       count(*) - count(DISTINCT canonico) FROM staging.org_variante;

-- 3) Sedes: fragmentos reconstruidos, país no reconocible y correcciones.
SELECT (SELECT count(*) FROM staging.ctg_crudo, string_to_table(locations, '|') s WHERE s ~ '^\s')
           AS fragmentos_unidos_por_pipe_interno,
       (SELECT count(*) FROM staging.l_sede WHERE pais IS NULL)            AS sedes_sin_pais,
       (SELECT count(*) FROM staging.ctg_crudo, string_to_table(locations, '|') s
         WHERE staging.fn_texto(s) ~ '(, New Mexico|, TN), Mexico$')    AS sedes_reasignadas_a_eeuu;

-- 4) Geografía de México: cómo se determinó la entidad de cada sede distinta.
SELECT metodo_entidad,
       count(*)                                            AS sedes_distintas,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS pct,
       count(*) FILTER (WHERE ciudad IS NOT NULL)          AS con_ciudad,
       count(*) FILTER (WHERE cp IS NOT NULL)              AS con_cp
  FROM staging.sede_mx_parseada
 GROUP BY metodo_entidad
 ORDER BY sedes_distintas DESC;

-- 5) Conflictos entre el texto y el código postal y cómo se resolvieron.
SELECT CASE WHEN metodo_entidad = 'codigo_postal_zm'
            THEN 'CDMX <-> Edo. Méx.: se usa el CP'
            ELSE 'otro conflicto: se usa el texto' END AS resolucion,
       count(*) AS sedes
  FROM staging.sede_mx_parseada
 WHERE conflicto_cp
 GROUP BY 1;

-- 6) Códigos postales reparados (4 o 6 dígitos en el texto original).
SELECT length(regexp_replace(substring(s.descripcion FROM ', (?:C\.?P\.? ?)?(\d{3,6})$'), '\D', '', 'g')) AS digitos_originales,
       count(*) AS sedes,
       count(p.cp) AS con_cp_valido_tras_limpieza
  FROM staging.sede_mx_parseada p
  JOIN (SELECT DISTINCT descripcion FROM staging.l_sede WHERE pais = 'Mexico') s USING (descripcion)
 WHERE s.descripcion ~ ', (C\.?P\.? ?)?\d{3,6}$'
 GROUP BY 1
 ORDER BY 1;

-- 7) Grafías de entidades resueltas: cuántos textos distintos terminaron en cada entidad.
SELECT e.nombre AS entidad, count(DISTINCT d.k) AS grafias_distintas, sum(d.apariciones) AS apariciones
  FROM staging.dic_token_geo d
  JOIN staging.ref_entidad e ON e.clave = d.clave
 WHERE d.rol = 'GEO'
 GROUP BY e.nombre
 ORDER BY grafias_distintas DESC
 LIMIT 10;
