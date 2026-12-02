-- =====================================================================
-- 04_sedes.sql                                  Etapa 2 · Limpieza (SQL)
-- La columna Locations es la más sucia del conjunto de datos:
--   (a) es una lista separada por "|", pero 485 nombres de institución
--       también contienen " | " (p. ej. "Cleveland Clinic | Pediatric
--       Nephrology"), así que partir por "|" deja fragmentos sin país;
--   (b) cada sede es un solo texto "Institución, Ciudad, Estado, CP, País"
--       con componentes opcionales y comas dentro de la institución;
--   (c) en México la misma entidad aparece con decenas de grafías y los
--       CP pierden su cero inicial (6700 en lugar de 06700).
--
-- Pasos:
--   1. l_sede: reconstruye los fragmentos (firma " | ") y separa el país.
--   2. tok_sede_mx: parte cada sede de México en componentes.
--   3. dic_token_geo: clasifica cada componente distinto una sola vez
--      (CP, genérico, institución, lugar reconocido o texto libre).
--   4. sede_mx_parseada: decide institución, ciudad, entidad y CP.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Todas las sedes (México y extranjero), una fila por estudio y sede
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.l_sede CASCADE;
CREATE TABLE staging.l_sede AS
WITH elementos AS (
    SELECT staging.fn_texto(c.nct_number) AS nct_id, t.s, t.o
      FROM staging.ctg_crudo c,
           string_to_table(c.locations, '|') WITH ORDINALITY AS t (s, o)
), marcados AS (
    -- un elemento continúa la sede anterior si el corte fue " | "
    SELECT *, CASE WHEN s ~ '^\s' AND lag(s) OVER w ~ '\s$' THEN 0 ELSE 1 END AS inicia
      FROM elementos
    WINDOW w AS (PARTITION BY nct_id ORDER BY o)
), agrupados AS (
    SELECT *, sum(inicia) OVER (PARTITION BY nct_id ORDER BY o) AS grupo
      FROM marcados
), sedes AS (
    SELECT nct_id, staging.fn_texto(string_agg(s, '|' ORDER BY o)) AS texto
      FROM agrupados
     GROUP BY nct_id, grupo
), con_pais AS (
    SELECT s.nct_id, s.texto, p.nombre AS pais
      FROM sedes s
      LEFT JOIN staging.ref_pais p ON p.nombre = regexp_replace(s.texto, '^.*, ', '')
)
SELECT DISTINCT
       nct_id,
       -- Corrección puntual: sedes registradas con país "Mexico" que están en
       -- EE. UU. (estado "New Mexico" o abreviatura "TN"). Ver EDA 08.
       CASE WHEN pais = 'Mexico' AND texto ~ '(, New Mexico|, TN), Mexico$'
            THEN 'United States' ELSE pais END AS pais,  -- NULL: no termina en un país
       CASE WHEN pais IS NULL THEN texto
            ELSE NULLIF(left(texto, length(texto) - length(pais) - 2), '')
       END AS descripcion                               -- la sede sin el país
  FROM con_pais
 WHERE texto IS NOT NULL;

-- ---------------------------------------------------------------------
-- 2. Componentes de cada sede distinta en México
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.tok_sede_mx CASCADE;
CREATE TABLE staging.tok_sede_mx AS
SELECT d.descripcion,
       t.i::int                                                          AS i,
       btrim(t.txt)                                                      AS txt,
       -- forma normalizada sin el número postal incrustado ("Tlalpan 14000")
       staging.fn_clave(regexp_replace(t.txt, '(c\.?\s?p\.?\s*)?\d{3,6}', ' ', 'gi')) AS k,
       btrim(t.txt) ~* '^(c\.?\s?p\.?[\s,.]*)?\d{3,6}$'                  AS es_cp
  FROM (SELECT DISTINCT descripcion FROM staging.l_sede
         WHERE pais = 'Mexico' AND descripcion IS NOT NULL) d,
       unnest(string_to_array(d.descripcion, ', ')) WITH ORDINALITY AS t (txt, i);

-- ---------------------------------------------------------------------
-- 3. Diccionario de componentes: cada forma normalizada se clasifica
--    una sola vez (reutilizable y revisable a mano).
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.dic_token_geo CASCADE;
CREATE TABLE staging.dic_token_geo AS
WITH formas AS (
    SELECT k, count(*) AS apariciones
      FROM staging.tok_sede_mx
     WHERE NOT es_cp
     GROUP BY k
)
-- Orden de clasificación: genérico -> lugar con coincidencia fuerte (regla
-- o exacta, p. ej. "Col. Roma Norte") -> institución/domicilio -> lugar con
-- coincidencia débil (parcial o aproximada) -> texto libre.
SELECT f.k, f.apariciones,
       CASE WHEN staging.fn_es_generico(f.k)                      THEN 'GEN'
            WHEN l.metodo IN ('regla', 'exacto')                  THEN 'GEO'
            WHEN staging.fn_parece_institucion(f.k)               THEN 'INST'
            WHEN l.clave IS NOT NULL                              THEN 'GEO'
            ELSE 'TXT' END                                        AS rol,
       l.clave, l.ciudad, l.tipo, l.metodo, l.distancia
  FROM formas f
  LEFT JOIN LATERAL staging.fn_buscar_lugar(f.k) l ON NOT staging.fn_es_generico(f.k);

-- Los datos de lugar solo se conservan para los componentes clasificados GEO.
UPDATE staging.dic_token_geo
   SET clave = NULL, ciudad = NULL, tipo = NULL, metodo = NULL, distancia = NULL
 WHERE rol <> 'GEO';

-- ---------------------------------------------------------------------
-- 4. Decisión por sede
--    p   = último componente reconocido como lugar (GEO)
--    q   = componente relevante inmediatamente anterior a p
--    rac = inicio de la racha de componentes GEO que termina en p
--    Reglas:
--      tipo(p) = 'C' (ciudad)  -> ciudad y entidad de p
--      tipo(p) = 'E' (estado)  -> entidad de p; ciudad = q si q es ciudad
--                                 o texto libre
--      tipo(p) = 'A' (ambiguo) -> si q es ciudad/texto, p es el estado y
--                                 q la ciudad; si no, p es la capital
--      sin GEO                 -> entidad por el prefijo del CP
--    Si la entidad no se puede determinar se usa '00' (no especificada).
-- ---------------------------------------------------------------------
-- Tablas temporales indexadas: las subconsultas laterales de abajo buscan
-- por (descripcion, seq) y sin índice el costo sería cuadrático.
DROP TABLE IF EXISTS pg_temp.t_tok;
CREATE TEMP TABLE t_tok AS
SELECT s.descripcion, s.i, s.txt, s.es_cp,
       CASE WHEN s.es_cp THEN 'CP' ELSE d.rol END AS rol,
       d.clave, d.ciudad, d.tipo
  FROM staging.tok_sede_mx s
  LEFT JOIN staging.dic_token_geo d ON d.k IS NOT DISTINCT FROM s.k AND NOT s.es_cp;
CREATE INDEX ON t_tok (descripcion, i);

DROP TABLE IF EXISTS pg_temp.t_rel;
CREATE TEMP TABLE t_rel AS      -- componentes relevantes (sin CP ni genéricos), numerados
SELECT t.*, row_number() OVER (PARTITION BY descripcion ORDER BY i) AS seq
  FROM t_tok t WHERE rol IN ('GEO', 'INST', 'TXT');
CREATE INDEX ON t_rel (descripcion, seq);
ANALYZE t_tok, t_rel;

DROP TABLE IF EXISTS staging.sede_mx_parseada CASCADE;
CREATE TABLE staging.sede_mx_parseada AS
WITH t AS (
    SELECT * FROM t_tok
), rel AS (
    SELECT * FROM t_rel
), cp AS (             -- CP: el componente postal más a la derecha
    SELECT DISTINCT ON (descripcion) descripcion,
           regexp_replace(CASE WHEN es_cp THEN txt
                               ELSE substring(txt FROM '(?:^|\D)(\d{5})(?:\D|$)') END,
                          '\D', '', 'g') AS cp_digitos
      FROM t
     -- CP puro ("06700", "C.P. 06700") o incrustado en un componente de lugar
     -- que no sea el primero ("Tlalpan 14000", "ZC 44160"); el primer componente
     -- suele ser la institución y puede traer códigos ("N01235 4005").
     WHERE es_cp
        OR (i > 1 AND rol IN ('GEO', 'GEN', 'TXT') AND txt ~ '(^|\D)\d{5}(\D|$)')
     ORDER BY descripcion, es_cp DESC, i DESC
), ult AS (
    SELECT DISTINCT ON (descripcion)
           descripcion, seq AS seq_p, clave AS clave_p, ciudad AS ciudad_p, tipo AS tipo_p
      FROM rel WHERE rol = 'GEO'
     ORDER BY descripcion, seq DESC
), racha AS (
    SELECT u.descripcion,
           coalesce(max(r.seq) FILTER (WHERE r.rol <> 'GEO' AND r.seq < u.seq_p), 0) + 1 AS seq_g
      FROM ult u JOIN rel r USING (descripcion)
     GROUP BY u.descripcion
), cp_pre AS (         -- entidad que indica el CP (normalización estándar)
    SELECT c.descripcion, pc.clave AS clave_cp
      FROM cp c
      JOIN staging.ref_cp_prefijo pc ON pc.prefijo = left(staging.fn_cp_normalizar(c.cp_digitos), 2)
), con_geo AS (
    -- S  = componente de estado (p, si es de tipo E o A)
    -- Cc = ciudad reconocida en la racha (p si es de tipo C; si no, la más a
    --      la derecha antes de p con tipo C o A)
    -- Si S y Cc indican entidades distintas, el CP decide; sin CP gana la
    -- ciudad: el estado escrito suele ser el erróneo ("Mexicali, Baja
    -- California Sur, 21100"; "Chihuahua, Chiapas, 31217").
    SELECT u.descripcion,
           CASE
             WHEN u.tipo_p = 'C' OR cc.clave IS NULL OR cc.clave = u.clave_p THEN coalesce(
                    CASE WHEN u.tipo_p = 'C' THEN u.clave_p END, u.clave_p)
             WHEN cp.clave_cp = cc.clave   THEN cc.clave
             WHEN cp.clave_cp = u.clave_p  THEN u.clave_p
             ELSE cc.clave
           END AS clave_texto,
           CASE
             WHEN u.tipo_p = 'C' THEN u.ciudad_p
             WHEN cc.clave IS NOT NULL AND cc.clave = u.clave_p THEN cc.ciudad
             WHEN cc.clave IS NOT NULL AND cp.clave_cp IS DISTINCT FROM cc.clave
                                       AND cp.clave_cp = u.clave_p
                  THEN CASE WHEN u.tipo_p = 'A' THEN u.ciudad_p END
             WHEN cc.clave IS NOT NULL THEN cc.ciudad
             -- texto libre sin dígitos (un código de sitio no es una ciudad)
             WHEN q.rol = 'TXT' AND q.txt !~ '\d' THEN staging.fn_texto(q.txt)
             WHEN u.tipo_p = 'A' THEN u.ciudad_p
           END AS ciudad,
           CASE
             WHEN u.tipo_p <> 'C' AND cc.clave IS NULL AND q.rol = 'TXT' AND q.txt !~ '\d'
                  THEN u.seq_p - 1
             ELSE rg.seq_g
           END AS seq_fin_inst
      FROM ult u
      JOIN racha rg USING (descripcion)
      LEFT JOIN t_rel q ON q.descripcion = u.descripcion AND q.seq = u.seq_p - 1
      LEFT JOIN cp_pre cp ON cp.descripcion = u.descripcion
      LEFT JOIN LATERAL (
            SELECT r.clave, r.ciudad FROM t_rel r
             WHERE r.descripcion = u.descripcion AND r.rol = 'GEO'
               AND r.tipo IN ('C', 'A')
               AND r.seq BETWEEN rg.seq_g AND u.seq_p - 1
             ORDER BY r.seq DESC LIMIT 1) cc ON u.tipo_p <> 'C'
), sin_geo AS (        -- sin lugar reconocido: el último texto libre (si no es
                       -- el único componente) se toma como ciudad
    SELECT d.descripcion, NULL::char(2) AS clave_texto,
           staging.fn_texto(tf.txt) AS ciudad,
           coalesce(tf.seq, 2147483647) AS seq_fin_inst
      FROM (SELECT DISTINCT descripcion FROM t) d
      LEFT JOIN LATERAL (
            SELECT r.seq, r.txt FROM t_rel r
             WHERE r.descripcion = d.descripcion AND r.rol = 'TXT' AND r.seq > 1 AND r.txt !~ '\d'
             ORDER BY r.seq DESC LIMIT 1) tf ON true
     WHERE NOT EXISTS (SELECT 1 FROM ult u WHERE u.descripcion = d.descripcion)
), decision AS (
    SELECT * FROM con_geo
    UNION ALL
    SELECT * FROM sin_geo
), inst AS (
    SELECT dd.descripcion,
           string_agg(r.txt, ', ' ORDER BY r.seq) FILTER (WHERE r.seq < dd.seq_fin_inst) AS institucion
      FROM decision dd
      LEFT JOIN rel r USING (descripcion)
     GROUP BY dd.descripcion
), cp_reparado AS (
    -- 4 dígitos: normalmente se perdió el 0 inicial (CDMX, 6700 -> 06700),
    -- pero fuera de la CDMX a veces falta el 0 final (Oaxaca, 6800 -> 68000).
    -- Se elige la variante consistente con la entidad escrita en el texto.
    -- Un CP cuyo prefijo no existe en SEPOMEX se descarta (NULL).
    SELECT d.descripcion, d.clave_texto,
           CASE
             WHEN length(c.cp_digitos) = 4 AND d.clave_texto IS NOT NULL
              AND p1.clave IS DISTINCT FROM d.clave_texto AND p2.clave = d.clave_texto
             THEN c.cp_digitos || '0'
             WHEN p1.clave IS NOT NULL THEN staging.fn_cp_normalizar(c.cp_digitos)
           END::char(5) AS cp
      FROM decision d
      LEFT JOIN cp c USING (descripcion)
      LEFT JOIN staging.ref_cp_prefijo p1 ON p1.prefijo = left(staging.fn_cp_normalizar(c.cp_digitos), 2)
      LEFT JOIN staging.ref_cp_prefijo p2 ON length(c.cp_digitos) = 4 AND p2.prefijo = left(c.cp_digitos || '0', 2)
), final AS (
    -- Entidad final:
    --   sin texto reconocido          -> la del CP (o '00')
    --   texto y CP coinciden          -> esa
    --   CDMX <-> Estado de México     -> la del CP (confusión frecuente en la
    --                                    zona metropolitana: "State of Mexico"
    --                                    para institutos de Tlalpan/Coyoacán)
    --   cualquier otro conflicto      -> la del texto (el CP trae el error)
    SELECT r.descripcion, r.cp, r.clave_texto, pc.clave AS clave_cp,
           CASE
             WHEN r.clave_texto IS NULL THEN coalesce(pc.clave, '00')
             WHEN pc.clave IS NULL OR pc.clave = r.clave_texto THEN r.clave_texto
             WHEN r.clave_texto IN ('09', '15') AND pc.clave IN ('09', '15') THEN pc.clave
             ELSE r.clave_texto
           END::char(2) AS clave_entidad
      FROM cp_reparado r
      LEFT JOIN staging.ref_cp_prefijo pc ON pc.prefijo = left(r.cp, 2)
)
SELECT f.descripcion,
       CASE WHEN staging.fn_es_generico(staging.fn_clave(i.institucion))
            THEN NULL ELSE i.institucion END                               AS institucion,
       CASE
         WHEN f.clave_entidad = '09' THEN 'Ciudad de México'   -- una sola ciudad
         WHEN f.clave_entidad = f.clave_texto THEN d.ciudad
         ELSE (SELECT r.ciudad FROM t_rel r                     -- la entidad cambió por el CP:
                WHERE r.descripcion = f.descripcion AND r.rol = 'GEO'
                  AND r.tipo IN ('C', 'A') AND r.clave = f.clave_entidad
                ORDER BY r.seq DESC LIMIT 1)
       END                                                                 AS ciudad,
       f.clave_entidad,
       f.cp,
       CASE WHEN f.clave_texto IS NULL AND f.clave_cp IS NOT NULL THEN 'codigo_postal'
            WHEN f.clave_texto IS NULL                            THEN 'sin_dato'
            WHEN f.clave_entidad <> f.clave_texto                 THEN 'codigo_postal_zm'
            ELSE 'texto' END                                               AS metodo_entidad,
       (f.clave_texto IS NOT NULL AND f.clave_cp IS NOT NULL
        AND f.clave_texto <> f.clave_cp)                                   AS conflicto_cp
  FROM final f
  JOIN decision d USING (descripcion)
  LEFT JOIN inst i USING (descripcion);

ALTER TABLE staging.sede_mx_parseada ADD PRIMARY KEY (descripcion);

COMMENT ON TABLE staging.sede_mx_parseada IS
    'Sedes en México con institución, ciudad, entidad (clave INEGI) y CP estandarizados';

-- ---------------------------------------------------------------------
-- Resumen de cobertura
-- ---------------------------------------------------------------------
SELECT count(*)                                              AS sedes_estudio,
       count(*) FILTER (WHERE pais IS NULL)                  AS sin_pais_reconocible,
       count(*) FILTER (WHERE pais = 'Mexico')               AS sedes_estudio_mexico
  FROM staging.l_sede;

SELECT metodo_entidad, count(*) AS sedes_distintas,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS pct
  FROM staging.sede_mx_parseada
 GROUP BY metodo_entidad
 ORDER BY sedes_distintas DESC;
