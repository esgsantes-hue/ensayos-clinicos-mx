-- =====================================================================
-- 00_crear_base.sql
-- Crea (o vuelve a crear) la base de datos del proyecto.
-- Ejecutar conectado a la base "postgres":
--     psql -h localhost -p 5423 -U postgres -d postgres -f sql/00_configuracion/00_crear_base.sql
-- ¡Cuidado! Borra la base ensayos_mx si ya existe.
-- =====================================================================
DROP DATABASE IF EXISTS ensayos_mx WITH (FORCE);
CREATE DATABASE ensayos_mx
    ENCODING 'UTF8'
    TEMPLATE template0;

COMMENT ON DATABASE ensayos_mx IS
    'Proyecto final COM-12101: ensayos clínicos con sede en México (ClinicalTrials.gov)';
