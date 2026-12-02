-- =====================================================================
-- 03_funciones_apoyo.sql
-- Funciones reutilizables para la exploración y la limpieza. Todo en SQL
-- y PL/pgSQL (deck "Programación en el motor con PL/pgSQL"): la lógica de
-- limpieza vive en el motor y se aplica igual sin importar el cliente.
-- =====================================================================

-- ---------------------------------------------------------------------
-- staging.fn_texto(x): limpia un texto libre
--   * repara "mojibake" (UTF-8 leído como Latin-1, p. ej. 'Nuevo LeÃ³n')
--   * quita espacios al inicio y al final y colapsa espacios repetidos
--   * convierte la cadena vacía en NULL
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION staging.fn_reparar_mojibake(x text)
RETURNS text
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF x IS NULL OR x !~ '[ÃÂ]' THEN
        RETURN x;
    END IF;
    -- Si el texto se vuelve a codificar a Latin-1 y se lee como UTF-8,
    -- se recupera el original. Si no es posible, se deja como estaba.
    BEGIN
        RETURN convert_from(convert_to(x, 'LATIN1'), 'UTF8');
    EXCEPTION WHEN others THEN
        RETURN x;
    END;
END;
$$;

CREATE OR REPLACE FUNCTION staging.fn_texto(x text)
RETURNS text
LANGUAGE sql IMMUTABLE AS $$
    SELECT NULLIF(btrim(regexp_replace(staging.fn_reparar_mojibake(x), '\s+', ' ', 'g')), '');
$$;

-- ---------------------------------------------------------------------
-- staging.fn_clave(x): clave de comparación para detectar duplicados
-- categóricos que solo difieren en mayúsculas, acentos, puntuación o
-- espacios ('Instituto Mexicano del Seguro Social' = 'INSTITUTO MEXICANO
-- DEL SEGURO SOCIAL' = 'Instituto Mexicano del Seguro Social.').
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION staging.fn_clave(x text)
RETURNS text
LANGUAGE sql IMMUTABLE AS $$
    SELECT NULLIF(btrim(regexp_replace(
               lower(public.unaccent(staging.fn_texto(x))),
               '[^a-z0-9]+', ' ', 'g')), '');
$$;

-- staging.fn_clave_compacta(x): igual que fn_clave pero sin espacios, para
-- unir variantes como 'COVID 19' / 'COVID-19' / 'Covid19'.
CREATE OR REPLACE FUNCTION staging.fn_clave_compacta(x text)
RETURNS text
LANGUAGE sql IMMUTABLE AS $$
    SELECT NULLIF(replace(staging.fn_clave(x), ' ', ''), '');
$$;

-- staging.fn_clave_condicion(x): clave de condiciones insensible al orden de
-- las palabras, para unir la forma invertida de MeSH con la natural:
-- 'Arthritis, Rheumatoid' = 'Rheumatoid Arthritis'; 'Breast Neoplasms' =
-- 'Neoplasms, Breast'. Antes de ordenar, une número con su palabra
-- ('COVID 19' -> 'covid19') y los prefijos sueltos ('Non Small' -> 'nonsmall').
CREATE OR REPLACE FUNCTION staging.fn_clave_condicion(x text)
RETURNS text
LANGUAGE sql IMMUTABLE AS $$
    SELECT NULLIF(array_to_string(ARRAY(
               SELECT DISTINCT w
                 FROM unnest(string_to_array(
                        regexp_replace(
                          regexp_replace(staging.fn_clave(x), '([a-z]) ([0-9])', '\1\2', 'g'),
                          '\m(non|pre|post|anti|co|re|sub)\s', '\1', 'g'), ' ')) AS w
                ORDER BY w), ' '), '');
$$;

-- ---------------------------------------------------------------------
-- staging.fn_fecha(x): convierte las fechas del CSV a DATE.
--   'YYYY-MM-DD' -> esa fecha;  'YYYY-MM' -> día 1 de ese mes;  otro -> NULL
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION staging.fn_fecha(x text)
RETURNS date
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
             WHEN btrim(x) ~ '^\d{4}-\d{2}-\d{2}$' THEN btrim(x)::date
             WHEN btrim(x) ~ '^\d{4}-\d{2}$'       THEN (btrim(x) || '-01')::date
           END;
$$;

-- ---------------------------------------------------------------------
-- staging.fn_lista(x, sep): parte una celda con lista en elementos
-- limpios (sin vacíos), conservando el orden original.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION staging.fn_lista(x text, sep text DEFAULT '|')
RETURNS TABLE (orden int, elemento text)
LANGUAGE sql IMMUTABLE AS $$
    SELECT row_number() OVER ()::int, e
      FROM (SELECT staging.fn_texto(t) AS e
              FROM string_to_table(x, sep) AS t) s
     WHERE e IS NOT NULL;
$$;

-- ---------------------------------------------------------------------
-- staging.perfil_columnas(esquema, tabla): perfil de TODAS las columnas
-- de una tabla con SQL dinámico (EXECUTE format). Devuelve, por columna:
-- filas, nulos (NULL o vacío), % de nulos, valores distintos, si todos sus
-- valores son únicos y un ejemplo. Sirve para las preguntas "valores
-- únicos" y "valores nulos" del análisis exploratorio.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION staging.perfil_columnas(p_esquema text, p_tabla text)
RETURNS TABLE (posicion int, columna text, filas bigint, nulos bigint,
               pct_nulos numeric, distintos bigint, todos_unicos boolean,
               ejemplo text)
LANGUAGE plpgsql STABLE AS $$
DECLARE
    c record;
BEGIN
    FOR c IN
        SELECT column_name, ordinal_position
          FROM information_schema.columns
         WHERE table_schema = p_esquema
           AND table_name   = p_tabla
           AND column_name <> 'fila_id'
         ORDER BY ordinal_position
    LOOP
        RETURN QUERY EXECUTE format($q$
            SELECT %s::int, %L::text,
                   count(*),
                   count(*) - count(v),
                   round(100.0 * (count(*) - count(v)) / NULLIF(count(*), 0), 2),
                   count(DISTINCT v),
                   (count(DISTINCT v) = count(*)),
                   left(min(v), 50)
              FROM (SELECT NULLIF(btrim(%I::text), '') AS v FROM %I.%I) s
        $q$, c.ordinal_position - 1, c.column_name, c.column_name, p_esquema, p_tabla);
    END LOOP;
END;
$$;
