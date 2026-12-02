-- =====================================================================
-- 04_carga_normalizada.sql                         Etapa 3 · Normalización
-- Carga del esquema normalizado a partir de las tablas limpias de staging
-- (INSERT ... SELECT, deck "Definición y modificación de datos en SQL").
-- Orden: catálogos -> geografía -> organizaciones -> estudios -> listas.
-- Todo dentro de una transacción: o se carga completo o no se carga nada.
-- =====================================================================
BEGIN;

-- ---------------------------------------------------------------------
-- 1. Catálogos de dominio
-- ---------------------------------------------------------------------
INSERT INTO ensayos.estatus_estudio (codigo, descripcion, es_activo) VALUES
 ('RECRUITING',                'Reclutando',                                        true),
 ('NOT_YET_RECRUITING',        'Aún no recluta',                                    true),
 ('ENROLLING_BY_INVITATION',   'Inscripción por invitación',                        true),
 ('ACTIVE_NOT_RECRUITING',     'Activo, sin reclutar',                              true),
 ('SUSPENDED',                 'Suspendido temporalmente',                          true),
 ('COMPLETED',                 'Concluido',                                         false),
 ('TERMINATED',                'Terminado anticipadamente',                         false),
 ('WITHDRAWN',                 'Retirado antes de inscribir participantes',         false),
 ('UNKNOWN',                   'Desconocido (sin verificar en más de dos años)',    false),
 ('AVAILABLE',                 'Disponible (acceso ampliado)',                      true),
 ('TEMPORARILY_NOT_AVAILABLE', 'Temporalmente no disponible (acceso ampliado)',     true),
 ('NO_LONGER_AVAILABLE',       'Ya no disponible (acceso ampliado)',                false),
 ('APPROVED_FOR_MARKETING',    'Aprobado para comercialización (acceso ampliado)',  false),
 ('WITHHELD',                  'Información retenida',                              false);

INSERT INTO ensayos.tipo_estudio (codigo, descripcion) VALUES
 ('INTERVENTIONAL',  'Intervencional (ensayo clínico)'),
 ('OBSERVATIONAL',   'Observacional'),
 ('EXPANDED_ACCESS', 'Acceso ampliado (uso compasivo)');

INSERT INTO ensayos.clase_organizacion (codigo, descripcion) VALUES
 ('INDUSTRY',  'Industria farmacéutica o de dispositivos'),
 ('OTHER',     'Otra: universidades, hospitales, fundaciones'),
 ('OTHER_GOV', 'Gobierno (distinto del gobierno federal de EE. UU.)'),
 ('NIH',       'Institutos Nacionales de Salud de EE. UU.'),
 ('FED',       'Gobierno federal de EE. UU.'),
 ('NETWORK',   'Red o consorcio de investigación'),
 ('INDIV',     'Persona física'),
 ('AMBIG',     'Ambigua'),
 ('UNKNOWN',   'Desconocida');

INSERT INTO ensayos.fase (codigo, descripcion, orden) VALUES
 ('EARLY_PHASE1', 'Fase 1 temprana',              1),
 ('PHASE1',       'Fase 1',                       2),
 ('PHASE2',       'Fase 2',                       3),
 ('PHASE3',       'Fase 3',                       4),
 ('PHASE4',       'Fase 4 (poscomercialización)', 5),
 ('NA',           'No aplica',                    6);

INSERT INTO ensayos.grupo_edad (codigo, descripcion, edad_minima, edad_maxima) VALUES
 ('CHILD',       'Niñas y niños (0 a 17 años)',      0,   17),
 ('ADULT',       'Adultos (18 a 64 años)',           18,  64),
 ('OLDER_ADULT', 'Adultos mayores (65 años o más)',  65,  NULL);

INSERT INTO ensayos.tipo_intervencion (codigo, descripcion) VALUES
 ('DRUG',                'Fármaco'),
 ('BIOLOGICAL',          'Biológico (vacunas, anticuerpos, hemoderivados)'),
 ('DEVICE',              'Dispositivo médico'),
 ('PROCEDURE',           'Procedimiento o cirugía'),
 ('BEHAVIORAL',          'Intervención conductual'),
 ('DIETARY_SUPPLEMENT',  'Suplemento alimenticio'),
 ('DIAGNOSTIC_TEST',     'Prueba diagnóstica'),
 ('RADIATION',           'Radiación'),
 ('GENETIC',             'Intervención genética'),
 ('COMBINATION_PRODUCT', 'Producto combinado'),
 ('OTHER',               'Otra');

-- ---------------------------------------------------------------------
-- 2. Geografía
-- ---------------------------------------------------------------------
INSERT INTO ensayos.pais (nombre)
SELECT DISTINCT pais FROM staging.l_sede WHERE pais IS NOT NULL ORDER BY 1;
INSERT INTO ensayos.pais (nombre) VALUES ('(No especificado)');

INSERT INTO ensayos.entidad_federativa (clave, nombre, abreviatura, poblacion_2020)
SELECT clave, nombre, abreviatura, poblacion_2020 FROM staging.ref_entidad
UNION ALL
SELECT '00', '(No especificada)', 'ND', NULL
ORDER BY 1;

INSERT INTO ensayos.ciudad (clave_entidad, nombre)
SELECT DISTINCT clave_entidad, coalesce(ciudad, '(no especificada)')
  FROM staging.sede_mx_parseada
 ORDER BY 1, 2;

-- ---------------------------------------------------------------------
-- 3. Organizaciones y estudios
-- ---------------------------------------------------------------------
INSERT INTO ensayos.organizacion (nombre, clase_codigo)
SELECT nombre, clase FROM staging.organizacion_limpia ORDER BY nombre;

INSERT INTO ensayos.estudio (
       nct_id, titulo, acronimo, resumen, estatus_codigo, tipo_estudio_codigo,
       patrocinador_id, sexo, participantes, asignacion, modelo_intervencion,
       enmascaramiento, proposito_principal, modelo_observacional, perspectiva_temporal,
       fecha_inicio, fecha_fin_primaria, fecha_fin, fecha_registro, fecha_resultados,
       fecha_actualizacion)
SELECT e.nct_id, e.titulo, e.acronimo, e.resumen, e.estatus, e.tipo_estudio,
       o.organizacion_id, e.sexo, e.participantes, e.asignacion, e.modelo_intervencion,
       e.enmascaramiento, e.proposito_principal, e.modelo_observacional, e.perspectiva_temporal,
       e.fecha_inicio, e.fecha_fin_primaria, e.fecha_fin, e.fecha_registro, e.fecha_resultados,
       e.fecha_actualizacion
  FROM staging.estudio_limpio e
  JOIN ensayos.organizacion o ON o.nombre = e.patrocinador;

-- ---------------------------------------------------------------------
-- 4. Atributos multivaluados
-- ---------------------------------------------------------------------
INSERT INTO ensayos.condicion (nombre)
SELECT DISTINCT condicion FROM staging.l_condicion ORDER BY 1;

INSERT INTO ensayos.estudio_condicion (nct_id, condicion_id)
SELECT l.nct_id, c.condicion_id
  FROM staging.l_condicion l JOIN ensayos.condicion c ON c.nombre = l.condicion;

INSERT INTO ensayos.intervencion (tipo_codigo, nombre)
SELECT DISTINCT tipo, nombre FROM staging.l_intervencion ORDER BY 1, 2;

INSERT INTO ensayos.estudio_intervencion (nct_id, intervencion_id)
SELECT l.nct_id, i.intervencion_id
  FROM staging.l_intervencion l
  JOIN ensayos.intervencion i ON i.tipo_codigo = l.tipo AND i.nombre = l.nombre;

INSERT INTO ensayos.estudio_colaborador (nct_id, organizacion_id)
SELECT l.nct_id, o.organizacion_id
  FROM staging.l_colaborador l JOIN ensayos.organizacion o ON o.nombre = l.organizacion;

INSERT INTO ensayos.estudio_fase (nct_id, fase_codigo)
SELECT nct_id, fase FROM staging.l_fase;

INSERT INTO ensayos.estudio_grupo_edad (nct_id, grupo_codigo)
SELECT nct_id, grupo_edad FROM staging.l_grupo_edad;

INSERT INTO ensayos.estudio_rol_enmascarado (nct_id, rol)
SELECT nct_id, rol FROM staging.l_rol_enmascarado;

INSERT INTO ensayos.identificador_secundario (nct_id, identificador)
SELECT nct_id, identificador FROM staging.l_otro_id;

INSERT INTO ensayos.medida_resultado (nct_id, tipo, orden, descripcion)
SELECT nct_id, tipo, orden, descripcion FROM staging.l_medida;

INSERT INTO ensayos.documento (url, nct_id, tipo, etiqueta)
SELECT url, nct_id, tipo, etiqueta FROM staging.l_documento;

-- ---------------------------------------------------------------------
-- 5. Sedes
-- ---------------------------------------------------------------------
INSERT INTO ensayos.sede (pais_id, descripcion)
SELECT DISTINCT p.pais_id, l.descripcion
  FROM staging.l_sede l
  JOIN ensayos.pais p ON p.nombre = coalesce(l.pais, '(No especificado)');

INSERT INTO ensayos.sede_mexico (sede_id, ciudad_id, institucion, codigo_postal)
SELECT s.sede_id, c.ciudad_id, m.institucion, m.cp
  FROM staging.sede_mx_parseada m
  JOIN ensayos.pais p   ON p.nombre = 'Mexico'
  JOIN ensayos.sede s   ON s.pais_id = p.pais_id AND s.descripcion = m.descripcion
  JOIN ensayos.ciudad c ON c.clave_entidad = m.clave_entidad
                       AND c.nombre = coalesce(m.ciudad, '(no especificada)');

INSERT INTO ensayos.estudio_sede (nct_id, sede_id)
SELECT DISTINCT l.nct_id, s.sede_id
  FROM staging.l_sede l
  JOIN ensayos.pais p ON p.nombre = coalesce(l.pais, '(No especificado)')
  JOIN ensayos.sede s ON s.pais_id = p.pais_id AND s.descripcion = l.descripcion;

COMMIT;

ANALYZE;   -- estadísticas frescas para el planificador

-- Filas cargadas por tabla.
SELECT relname AS tabla, n_live_tup AS filas
  FROM pg_stat_user_tables
 WHERE schemaname = 'ensayos'
 ORDER BY relname;
