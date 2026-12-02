-- =====================================================================
-- 03_auditoria.sql                 Extra · Disparadores y auditoría inmutable
-- Siguiendo el deck "Disparadores (Triggers) y Auditoría Inmutable":
--   * Una sola función de auditoría universal (TG_TABLE_NAME, TG_OP,
--     to_jsonb(OLD), to_jsonb(NEW)) enlazada a TODAS las tablas del
--     esquema normalizado con disparadores AFTER ... FOR EACH ROW.
--   * La bitácora es inmutable: un disparador BEFORE UPDATE OR DELETE la
--     protege, y otro de sentencia bloquea TRUNCATE.
-- Se crea DESPUÉS de la carga masiva (el deck recomienda no auditar cargas
-- históricas). Todo cambio hecho por la API queda registrado aquí.
-- =====================================================================
DROP TABLE IF EXISTS auditoria.bitacora CASCADE;
CREATE TABLE auditoria.bitacora (
    id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    esquema        text        NOT NULL,
    tabla          text        NOT NULL,
    operacion      varchar(10) NOT NULL,
    estado_previo  jsonb,
    estado_nuevo   jsonb,
    usuario_db     text        NOT NULL DEFAULT current_user,
    aplicacion     text        DEFAULT NULLIF(current_setting('application_name', true), ''),
    transaccion    bigint      NOT NULL DEFAULT txid_current(),
    momento        timestamptz NOT NULL DEFAULT clock_timestamp()
);
COMMENT ON COLUMN auditoria.bitacora.aplicacion  IS 'application_name de la sesión (la API usa api-ensayos-mx)';
COMMENT ON COLUMN auditoria.bitacora.transaccion IS 'Agrupa los renglones escritos por una misma transacción (una petición de la API)';
COMMENT ON TABLE auditoria.bitacora IS 'Bitácora universal e inmutable de INSERT/UPDATE/DELETE en el esquema ensayos';

-- Función universal: en INSERT no hay OLD; en DELETE no hay NEW.
CREATE OR REPLACE FUNCTION auditoria.tr_fn_auditoria_universal()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO auditoria.bitacora (esquema, tabla, operacion, estado_previo, estado_nuevo)
    VALUES (TG_TABLE_SCHEMA, TG_TABLE_NAME, TG_OP,
            CASE WHEN TG_OP IN ('UPDATE', 'DELETE') THEN to_jsonb(OLD) END,
            CASE WHEN TG_OP IN ('INSERT', 'UPDATE') THEN to_jsonb(NEW) END);
    RETURN NULL;   -- AFTER: el valor de retorno se ignora
END;
$$;

-- Enlace a todas las tablas del esquema (una función, muchos disparadores).
DO $$
DECLARE
    t record;
BEGIN
    FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'ensayos' ORDER BY tablename
    LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS trg_auditoria_after ON ensayos.%I', t.tablename);
        EXECUTE format('CREATE TRIGGER trg_auditoria_after
                          AFTER INSERT OR UPDATE OR DELETE ON ensayos.%I
                          FOR EACH ROW EXECUTE FUNCTION auditoria.tr_fn_auditoria_universal()',
                       t.tablename);
    END LOOP;
END $$;

-- Inmutabilidad: nadie puede corregir ni borrar la historia.
CREATE OR REPLACE FUNCTION auditoria.tr_fn_bitacora_inmutable()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'La bitácora es inmutable: % no permitido', TG_OP
        USING ERRCODE = 'insufficient_privilege';
END;
$$;

CREATE TRIGGER trg_bitacora_inmutable_before
    BEFORE UPDATE OR DELETE ON auditoria.bitacora
    FOR EACH ROW EXECUTE FUNCTION auditoria.tr_fn_bitacora_inmutable();

CREATE TRIGGER trg_bitacora_sin_truncate
    BEFORE TRUNCATE ON auditoria.bitacora
    FOR EACH STATEMENT EXECUTE FUNCTION auditoria.tr_fn_bitacora_inmutable();

-- Prueba (se deshace): un UPDATE queda en la bitácora con el antes y el
-- después, y el intento de borrar la bitácora se rechaza.
BEGIN;
UPDATE ensayos.estudio SET acronimo = 'PRUEBA' WHERE nct_id = 'NCT03585179';
SELECT tabla, operacion, estado_previo ->> 'acronimo' AS antes, estado_nuevo ->> 'acronimo' AS despues
  FROM auditoria.bitacora ORDER BY id DESC LIMIT 1;
DO $$
BEGIN
    DELETE FROM auditoria.bitacora;
    RAISE NOTICE 'ERROR DE DISEÑO: la bitácora permitió un DELETE';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'DELETE rechazado como se esperaba: %', SQLERRM;
END $$;
ROLLBACK;
