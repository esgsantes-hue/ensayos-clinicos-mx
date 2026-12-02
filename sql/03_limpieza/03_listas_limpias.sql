-- =====================================================================
-- 03_listas_limpias.sql                        Etapa 2 · Limpieza (SQL)
-- Atributos MULTIVALUADOS: cada celda con lista se separa en filas (una
-- por elemento), se limpia cada elemento y se unifican las grafías.
-- Resultado: una tabla l_* por lista, sin elementos repetidos.
--
-- Unificación de grafías (duplicados categóricos del EDA):
--   variantes con la misma clave compacta (sin mayúsculas, acentos,
--   puntuación ni espacios; en condiciones, además sin importar el orden de
--   las palabras) se reemplazan por una forma canónica:
--   la más frecuente; en empate, la que no está toda en MAYÚSCULAS, luego
--   la que conserva acentos (más bytes UTF-8) y luego orden alfabético.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Organizaciones (patrocinadores y colaboradores)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.org_variante CASCADE;
CREATE TABLE staging.org_variante AS
WITH menciones AS (
    SELECT staging.fn_texto(sponsor) AS nombre FROM staging.ctg_crudo
    UNION ALL
    SELECT l.elemento FROM staging.ctg_crudo c, staging.fn_lista(c.collaborators) l
), variantes AS (
    SELECT staging.fn_clave_compacta(nombre) AS clave, nombre, count(*) AS n
      FROM menciones WHERE nombre IS NOT NULL
     GROUP BY 1, 2
), canonica AS (
    SELECT DISTINCT ON (clave) clave, nombre AS canonico
      FROM variantes
     ORDER BY clave, n DESC, (nombre = upper(nombre)), octet_length(nombre) - length(nombre) DESC, nombre
)
SELECT v.nombre AS variante, c.canonico, v.n
  FROM variantes v JOIN canonica c USING (clave);

ALTER TABLE staging.org_variante ADD PRIMARY KEY (variante);

-- Organización canónica + su clase (Funder Type). La clase solo se conoce
-- para quien es patrocinador principal; la dependencia patrocinador ->
-- clase se verifica en sql/04_normalizacion/01_dependencias_funcionales.sql.
DROP TABLE IF EXISTS staging.organizacion_limpia CASCADE;
CREATE TABLE staging.organizacion_limpia AS
WITH clases AS (
    SELECT v.canonico,
           count(DISTINCT upper(staging.fn_texto(c.funder_type)))                 AS clases_distintas,
           mode() WITHIN GROUP (ORDER BY upper(staging.fn_texto(c.funder_type))) AS clase
      FROM staging.ctg_crudo c
      JOIN staging.org_variante v ON v.variante = staging.fn_texto(c.sponsor)
     GROUP BY v.canonico
)
SELECT o.canonico AS nombre, cl.clase, coalesce(cl.clases_distintas, 0) AS clases_distintas
  FROM (SELECT DISTINCT canonico FROM staging.org_variante) o
  LEFT JOIN clases cl USING (canonico);

ALTER TABLE staging.organizacion_limpia ADD PRIMARY KEY (nombre);

-- Control: al unificar grafías, ninguna organización debe quedar con dos clases.
SELECT count(*) AS organizaciones_con_clase_ambigua
  FROM staging.organizacion_limpia WHERE clases_distintas > 1;
ALTER TABLE staging.organizacion_limpia DROP COLUMN clases_distintas;

-- El patrocinador de cada estudio pasa a su forma canónica.
UPDATE staging.estudio_limpio e
   SET patrocinador = v.canonico
  FROM staging.org_variante v
 WHERE v.variante = e.patrocinador
   AND e.patrocinador IS DISTINCT FROM v.canonico;

-- ---------------------------------------------------------------------
-- 2. Condiciones
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.condicion_variante CASCADE;
CREATE TABLE staging.condicion_variante AS
WITH variantes AS (
    -- clave insensible a mayúsculas, acentos, puntuación y ORDEN de palabras
    SELECT staging.fn_clave_condicion(l.elemento) AS clave, l.elemento AS nombre, count(*) AS n
      FROM staging.ctg_crudo c, staging.fn_lista(c.conditions) l
     GROUP BY 1, 2
), canonica AS (
    SELECT DISTINCT ON (clave) clave, nombre AS canonico
      FROM variantes
     ORDER BY clave, n DESC, (nombre = upper(nombre)), octet_length(nombre) - length(nombre) DESC, nombre
)
SELECT v.nombre AS variante, c.canonico, v.n
  FROM variantes v JOIN canonica c USING (clave);

ALTER TABLE staging.condicion_variante ADD PRIMARY KEY (variante);

DROP TABLE IF EXISTS staging.l_condicion CASCADE;
CREATE TABLE staging.l_condicion AS
SELECT DISTINCT staging.fn_texto(c.nct_number) AS nct_id, v.canonico AS condicion
  FROM staging.ctg_crudo c
 CROSS JOIN LATERAL staging.fn_lista(c.conditions) l
  JOIN staging.condicion_variante v ON v.variante = l.elemento;

-- ---------------------------------------------------------------------
-- 3. Intervenciones: "TIPO: nombre" -> (tipo, nombre); el nombre se
--    unifica dentro de cada tipo. Se eliminan repeticiones en el estudio.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.intervencion_variante CASCADE;
CREATE TABLE staging.intervencion_variante AS
WITH elementos AS (
    SELECT substring(l.elemento FROM '^([A-Z_]+): ')                    AS tipo,
           staging.fn_texto(regexp_replace(l.elemento, '^[A-Z_]+: ', '')) AS nombre
      FROM staging.ctg_crudo c, staging.fn_lista(c.interventions) l
), variantes AS (
    SELECT tipo, staging.fn_clave_compacta(nombre) AS clave, nombre, count(*) AS n
      FROM elementos GROUP BY 1, 2, 3
), canonica AS (
    SELECT DISTINCT ON (tipo, clave) tipo, clave, nombre AS canonico
      FROM variantes
     ORDER BY tipo, clave, n DESC, (nombre = upper(nombre)), octet_length(nombre) - length(nombre) DESC, nombre
)
SELECT v.tipo, v.nombre AS variante, c.canonico, v.n
  FROM variantes v JOIN canonica c USING (tipo, clave);

ALTER TABLE staging.intervencion_variante ADD PRIMARY KEY (tipo, variante);

DROP TABLE IF EXISTS staging.l_intervencion CASCADE;
CREATE TABLE staging.l_intervencion AS
SELECT DISTINCT staging.fn_texto(c.nct_number) AS nct_id, v.tipo, v.canonico AS nombre
  FROM staging.ctg_crudo c
 CROSS JOIN LATERAL staging.fn_lista(c.interventions) l
  JOIN staging.intervencion_variante v
    ON v.tipo = substring(l.elemento FROM '^([A-Z_]+): ')
   AND v.variante = staging.fn_texto(regexp_replace(l.elemento, '^[A-Z_]+: ', ''));

-- ---------------------------------------------------------------------
-- 4. Colaboradores (organizaciones canónicas)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.l_colaborador CASCADE;
CREATE TABLE staging.l_colaborador AS
SELECT DISTINCT staging.fn_texto(c.nct_number) AS nct_id, v.canonico AS organizacion
  FROM staging.ctg_crudo c
 CROSS JOIN LATERAL staging.fn_lista(c.collaborators) l
  JOIN staging.org_variante v ON v.variante = l.elemento;

-- ---------------------------------------------------------------------
-- 5. Fases, grupos de edad y roles enmascarados (dominios cerrados)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.l_fase CASCADE;
CREATE TABLE staging.l_fase AS
SELECT DISTINCT staging.fn_texto(c.nct_number) AS nct_id, upper(l.elemento) AS fase
  FROM staging.ctg_crudo c, staging.fn_lista(c.phases) l;

DROP TABLE IF EXISTS staging.l_grupo_edad CASCADE;
CREATE TABLE staging.l_grupo_edad AS
SELECT DISTINCT staging.fn_texto(c.nct_number) AS nct_id, upper(l.elemento) AS grupo_edad
  FROM staging.ctg_crudo c, staging.fn_lista(c.age, ', ') l;

DROP TABLE IF EXISTS staging.l_rol_enmascarado CASCADE;
CREATE TABLE staging.l_rol_enmascarado AS
SELECT DISTINCT staging.fn_texto(c.nct_number) AS nct_id, upper(l.elemento) AS rol
  FROM staging.ctg_crudo c,
       staging.fn_lista(substring(c.study_design FROM 'Masking: [A-Z_]+ \(([^)]*)\)'), ', ') l;

-- ---------------------------------------------------------------------
-- 6. Otros identificadores del estudio (números de protocolo, EudraCT...)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.l_otro_id CASCADE;
CREATE TABLE staging.l_otro_id AS
SELECT DISTINCT staging.fn_texto(c.nct_number) AS nct_id, l.elemento AS identificador
  FROM staging.ctg_crudo c, staging.fn_lista(c.other_ids) l;

-- ---------------------------------------------------------------------
-- 7. Medidas de resultado (primarias, secundarias y otras). Cada elemento
--    se guarda como un texto atómico ("medida, descripción, plazo"): no se
--    parte en piezas porque la descripción y el plazo también contienen
--    comas y la separación sería ambigua. Se conserva el orden original.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.l_medida CASCADE;
CREATE TABLE staging.l_medida AS
SELECT staging.fn_texto(c.nct_number) AS nct_id, m.tipo, l.orden, l.elemento AS descripcion
  FROM staging.ctg_crudo c
 CROSS JOIN LATERAL (VALUES ('PRIMARIA',   c.primary_outcome_measures),
                            ('SECUNDARIA', c.secondary_outcome_measures),
                            ('OTRA',       c.other_outcome_measures)) AS m (tipo, celda)
 CROSS JOIN LATERAL staging.fn_lista(m.celda) l;

-- ---------------------------------------------------------------------
-- 8. Documentos: "Tipo[: etiqueta], URL" -> (tipo, etiqueta, url)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.l_documento CASCADE;
CREATE TABLE staging.l_documento AS
SELECT DISTINCT
       staging.fn_texto(c.nct_number)                                   AS nct_id,
       split_part(regexp_replace(l.elemento, ', https?://\S+$', ''), ': ', 1) AS tipo,
       NULLIF(substring(regexp_replace(l.elemento, ', https?://\S+$', '') FROM ': (.*)$'), '') AS etiqueta,
       substring(l.elemento FROM '(https?://\S+)$')                     AS url
  FROM staging.ctg_crudo c, staging.fn_lista(c.study_documents) l;

-- ---------------------------------------------------------------------
-- Resumen de la limpieza de listas: elementos antes y después.
-- ---------------------------------------------------------------------
SELECT 'condiciones'   AS lista,
       (SELECT count(*) FROM staging.ctg_crudo, string_to_table(conditions, '|'))    AS elementos_crudos,
       (SELECT count(*) FROM staging.l_condicion)                                    AS filas_limpias,
       (SELECT count(DISTINCT variante) FROM staging.condicion_variante)             AS grafias,
       (SELECT count(DISTINCT canonico) FROM staging.condicion_variante)             AS canonicas
UNION ALL
SELECT 'intervenciones',
       (SELECT count(*) FROM staging.ctg_crudo, string_to_table(interventions, '|')),
       (SELECT count(*) FROM staging.l_intervencion),
       (SELECT count(*) FROM staging.intervencion_variante),
       (SELECT count(DISTINCT (tipo, canonico)) FROM staging.intervencion_variante)
UNION ALL
SELECT 'organizaciones',
       (SELECT count(*) FROM staging.ctg_crudo) + (SELECT count(*) FROM staging.ctg_crudo, string_to_table(collaborators, '|')),
       (SELECT count(*) FROM staging.ctg_crudo) + (SELECT count(*) FROM staging.l_colaborador),
       (SELECT count(*) FROM staging.org_variante),
       (SELECT count(*) FROM staging.organizacion_limpia)
UNION ALL
SELECT 'otros identificadores',
       (SELECT count(*) FROM staging.ctg_crudo, string_to_table(other_ids, '|')),
       (SELECT count(*) FROM staging.l_otro_id), NULL, NULL
UNION ALL
SELECT 'medidas de resultado',
       (SELECT count(*) FROM staging.ctg_crudo c,
               LATERAL (VALUES (primary_outcome_measures), (secondary_outcome_measures), (other_outcome_measures)) v(x),
               string_to_table(v.x, '|')),
       (SELECT count(*) FROM staging.l_medida), NULL, NULL;
