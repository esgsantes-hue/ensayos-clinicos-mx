-- =====================================================================
-- 01_indices.sql                                   Extra · Índices (curso)
-- Metodología del deck "Índices en PostgreSQL 18": hipótesis -> medir sin
-- índice -> crear dentro de una transacción -> medir -> conservar solo lo
-- que gana. Las PK ya crean un B-tree único; las FK NO crean índice en la
-- tabla que referencia, y sin él cada búsqueda "estudios de una condición"
-- o cada DELETE en cascada recorre la tabla completa.
-- =====================================================================

-- 1) Medición (se deshace con ROLLBACK): estudios de una condición.
BEGIN;
SET LOCAL max_parallel_workers_per_gather = 0;   -- un solo proceso
SET LOCAL jit = off;                             -- sin compilación JIT
-- Medición A: sin índice sobre estudio_condicion(condicion_id)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT e.nct_id, e.titulo
  FROM ensayos.estudio_condicion ec
  JOIN ensayos.estudio e USING (nct_id)
 WHERE ec.condicion_id = (SELECT condicion_id FROM ensayos.condicion WHERE nombre = 'COVID-19');
-- El cambio que se compara
CREATE INDEX ix_estudio_condicion_condicion ON ensayos.estudio_condicion (condicion_id);
-- Medición B
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT e.nct_id, e.titulo
  FROM ensayos.estudio_condicion ec
  JOIN ensayos.estudio e USING (nct_id)
 WHERE ec.condicion_id = (SELECT condicion_id FROM ensayos.condicion WHERE nombre = 'COVID-19');
ROLLBACK;

-- 2) Medición: estudios que pasan por una sede (estudio_sede tiene 537 mil filas).
BEGIN;
SET LOCAL max_parallel_workers_per_gather = 0;
SET LOCAL jit = off;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*) FROM ensayos.estudio_sede WHERE sede_id = 1000;
CREATE INDEX ix_estudio_sede_sede ON ensayos.estudio_sede (sede_id);
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*) FROM ensayos.estudio_sede WHERE sede_id = 1000;
ROLLBACK;

-- 3) Índices que se conservan: uno por cada FK que no es prefijo de una PK.
CREATE INDEX IF NOT EXISTS ix_ciudad_entidad                ON ensayos.ciudad (clave_entidad);
CREATE INDEX IF NOT EXISTS ix_organizacion_clase            ON ensayos.organizacion (clase_codigo);
CREATE INDEX IF NOT EXISTS ix_estudio_estatus               ON ensayos.estudio (estatus_codigo);
CREATE INDEX IF NOT EXISTS ix_estudio_tipo                  ON ensayos.estudio (tipo_estudio_codigo);
CREATE INDEX IF NOT EXISTS ix_estudio_patrocinador          ON ensayos.estudio (patrocinador_id);
CREATE INDEX IF NOT EXISTS ix_estudio_condicion_condicion   ON ensayos.estudio_condicion (condicion_id);
CREATE INDEX IF NOT EXISTS ix_estudio_intervencion_interv   ON ensayos.estudio_intervencion (intervencion_id);
CREATE INDEX IF NOT EXISTS ix_estudio_colaborador_org       ON ensayos.estudio_colaborador (organizacion_id);
CREATE INDEX IF NOT EXISTS ix_estudio_fase_fase             ON ensayos.estudio_fase (fase_codigo);
CREATE INDEX IF NOT EXISTS ix_estudio_grupo_edad_grupo      ON ensayos.estudio_grupo_edad (grupo_codigo);
CREATE INDEX IF NOT EXISTS ix_documento_estudio             ON ensayos.documento (nct_id);
CREATE INDEX IF NOT EXISTS ix_sede_mexico_ciudad            ON ensayos.sede_mexico (ciudad_id);
CREATE INDEX IF NOT EXISTS ix_estudio_sede_sede             ON ensayos.estudio_sede (sede_id);
-- (sede.pais_id ya es prefijo de la restricción UNIQUE (pais_id, descripcion))

ANALYZE;
