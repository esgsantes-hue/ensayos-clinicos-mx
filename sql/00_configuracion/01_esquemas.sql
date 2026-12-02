-- =====================================================================
-- 01_esquemas.sql
-- Esquemas lógicos (deck "Definición y modificación de datos en SQL":
-- los esquemas organizan objetos en grupos lógicos y evitan colisiones).
--
--   staging    tablas de aterrizaje: el CSV crudo y sus versiones limpias
--   ensayos    esquema normalizado final (4NF): lo que consume la API
--   analisis   vistas y vistas materializadas para el análisis
--   auditoria  bitácora inmutable de cambios (disparadores)
-- =====================================================================
CREATE EXTENSION IF NOT EXISTS unaccent;       -- quitar acentos al comparar textos
CREATE EXTENSION IF NOT EXISTS fuzzystrmatch;  -- levenshtein(): tolerar errores de dedo

CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS ensayos;
CREATE SCHEMA IF NOT EXISTS analisis;
CREATE SCHEMA IF NOT EXISTS auditoria;

COMMENT ON SCHEMA staging   IS 'Aterrizaje y limpieza del CSV original (solo SQL)';
COMMENT ON SCHEMA ensayos   IS 'Esquema normalizado hasta 4NF';
COMMENT ON SCHEMA analisis  IS 'Vistas para el análisis de resultados';
COMMENT ON SCHEMA auditoria IS 'Bitácora inmutable de operaciones DML';
