-- =====================================================================
-- 03_ddl_esquema_normalizado.sql                   Etapa 3 · Normalización
-- Esquema final en 4NF (schema "ensayos"). Resultado de:
--   1) partir de la relación universal en 1NF (URA pura, Abiteboul, Hull y
--      Vianu 1995, §11.2, p. 252),
--   2) cortes de Heath por las dependencias funcionales de Σ  (-> BCNF),
--   3) cortes de Fagin por las dependencias multivaluadas      (-> 4NF),
--   4) tablas de dominio para los catálogos con descripción en español.
-- La derivación paso a paso está en docs/normalizacion.md.
--
-- Restricciones (deck "Definición y modificación de datos en SQL"):
--   PRIMARY KEY  hace cumplir la DF clave -> todo
--   UNIQUE       hace cumplir las otras claves candidatas
--   FOREIGN KEY  dependencias de inclusión (Abiteboul et al., cap. 9;
--                Ejemplo 11.2.16: R2[T] ⊆ R1[T])
--   CHECK        dominios y reglas entre columnas
-- =====================================================================
DROP SCHEMA IF EXISTS ensayos CASCADE;
CREATE SCHEMA ensayos;
COMMENT ON SCHEMA ensayos IS 'Esquema normalizado hasta 4NF';

-- ---------------------------------------------------------------------
-- Catálogos de dominio (códigos de ClinicalTrials.gov + descripción)
-- ---------------------------------------------------------------------
CREATE TABLE ensayos.estatus_estudio (
    codigo       varchar(30) PRIMARY KEY,
    descripcion  text        NOT NULL UNIQUE,
    es_activo    boolean     NOT NULL
);
COMMENT ON TABLE ensayos.estatus_estudio IS 'Estado general del estudio (Overall Status)';

CREATE TABLE ensayos.tipo_estudio (
    codigo       varchar(20) PRIMARY KEY,
    descripcion  text        NOT NULL UNIQUE
);
COMMENT ON TABLE ensayos.tipo_estudio IS 'Intervencional, observacional o acceso ampliado';

CREATE TABLE ensayos.clase_organizacion (
    codigo       varchar(12) PRIMARY KEY,
    descripcion  text        NOT NULL UNIQUE
);
COMMENT ON TABLE ensayos.clase_organizacion IS 'Clase de organización (Funder Type / Agency Class)';

CREATE TABLE ensayos.fase (
    codigo       varchar(15) PRIMARY KEY,
    descripcion  text        NOT NULL UNIQUE,
    orden        smallint    NOT NULL UNIQUE
);
COMMENT ON TABLE ensayos.fase IS 'Fase clínica del estudio';

CREATE TABLE ensayos.grupo_edad (
    codigo       varchar(12) PRIMARY KEY,
    descripcion  text        NOT NULL UNIQUE,
    edad_minima  smallint    NOT NULL CHECK (edad_minima >= 0),
    edad_maxima  smallint    CHECK (edad_maxima IS NULL OR edad_maxima >= edad_minima)
);
COMMENT ON TABLE ensayos.grupo_edad IS 'Grupos de edad estándar de ClinicalTrials.gov';

CREATE TABLE ensayos.tipo_intervencion (
    codigo       varchar(25) PRIMARY KEY,
    descripcion  text        NOT NULL UNIQUE
);
COMMENT ON TABLE ensayos.tipo_intervencion IS 'Tipo de intervención (fármaco, dispositivo, ...)';

-- ---------------------------------------------------------------------
-- Geografía
-- ---------------------------------------------------------------------
CREATE TABLE ensayos.pais (
    pais_id      smallint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre       text     NOT NULL UNIQUE
);
COMMENT ON TABLE ensayos.pais IS 'Países de las sedes (nombres como los publica ClinicalTrials.gov)';

CREATE TABLE ensayos.entidad_federativa (
    clave          char(2)    PRIMARY KEY CHECK (clave ~ '^\d{2}$'),
    nombre         text       NOT NULL UNIQUE,
    abreviatura    varchar(5) NOT NULL UNIQUE,
    poblacion_2020 integer    CHECK (poblacion_2020 > 0)
);
COMMENT ON TABLE ensayos.entidad_federativa IS
    'Entidades federativas (clave INEGI); 00 = no especificada. Población: Censo 2020';

CREATE TABLE ensayos.ciudad (
    ciudad_id      integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    clave_entidad  char(2) NOT NULL REFERENCES ensayos.entidad_federativa (clave),
    nombre         text    NOT NULL,
    CONSTRAINT uq_ciudad UNIQUE (clave_entidad, nombre)   -- "Guadalupe" existe en JAL y NL
);
COMMENT ON TABLE ensayos.ciudad IS 'Ciudades de México; se identifican por (entidad, nombre)';

-- ---------------------------------------------------------------------
-- Organizaciones y estudios
-- ---------------------------------------------------------------------
CREATE TABLE ensayos.organizacion (
    organizacion_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre          text        NOT NULL UNIQUE,
    clase_codigo    varchar(12) REFERENCES ensayos.clase_organizacion (codigo)
);
COMMENT ON TABLE  ensayos.organizacion IS 'Patrocinadores y colaboradores (corte de Heath por patrocinador -> clase)';
COMMENT ON COLUMN ensayos.organizacion.clase_codigo IS 'NULL si la organización solo aparece como colaboradora';

CREATE TABLE ensayos.estudio (
    nct_id               char(11)    PRIMARY KEY CHECK (nct_id ~ '^NCT\d{8}$'),
    titulo               text        NOT NULL,
    acronimo             text,
    resumen              text        NOT NULL,
    estatus_codigo       varchar(30) NOT NULL REFERENCES ensayos.estatus_estudio (codigo),
    tipo_estudio_codigo  varchar(20) NOT NULL REFERENCES ensayos.tipo_estudio (codigo),
    patrocinador_id      integer     NOT NULL REFERENCES ensayos.organizacion (organizacion_id),
    sexo                 varchar(6)  NOT NULL CHECK (sexo IN ('ALL', 'FEMALE', 'MALE')),
    participantes        integer     CHECK (participantes >= 0),
    asignacion           varchar(15) CHECK (asignacion IN ('RANDOMIZED', 'NON_RANDOMIZED', 'NA')),
    modelo_intervencion  varchar(15) CHECK (modelo_intervencion IN
                             ('SINGLE_GROUP', 'PARALLEL', 'CROSSOVER', 'FACTORIAL', 'SEQUENTIAL')),
    enmascaramiento      varchar(10) CHECK (enmascaramiento IN
                             ('NONE', 'SINGLE', 'DOUBLE', 'TRIPLE', 'QUADRUPLE')),
    proposito_principal  varchar(25) CHECK (proposito_principal IN
                             ('TREATMENT', 'PREVENTION', 'DIAGNOSTIC', 'ECT', 'SUPPORTIVE_CARE',
                              'SCREENING', 'HEALTH_SERVICES_RESEARCH', 'BASIC_SCIENCE',
                              'DEVICE_FEASIBILITY', 'OTHER')),
    modelo_observacional varchar(25) CHECK (modelo_observacional IN
                             ('COHORT', 'CASE_CONTROL', 'CASE_ONLY', 'CASE_CROSSOVER',
                              'ECOLOGIC_OR_COMMUNITY', 'FAMILY_BASED', 'DEFINED_POPULATION',
                              'NATURAL_HISTORY', 'OTHER')),
    perspectiva_temporal varchar(15) CHECK (perspectiva_temporal IN
                             ('RETROSPECTIVE', 'PROSPECTIVE', 'CROSS_SECTIONAL', 'OTHER')),
    fecha_inicio         date,
    fecha_fin_primaria   date,
    fecha_fin            date,
    fecha_registro       date        NOT NULL,
    fecha_resultados     date,
    fecha_actualizacion  date        NOT NULL,
    CONSTRAINT ck_estudio_fin_vs_inicio   CHECK (fecha_fin >= fecha_inicio),
    CONSTRAINT ck_estudio_primaria_vs_fin CHECK (fecha_fin_primaria <= fecha_fin),
    CONSTRAINT ck_estudio_resultados      CHECK (fecha_resultados >= fecha_registro),
    CONSTRAINT ck_estudio_actualizacion   CHECK (fecha_actualizacion >= fecha_registro)
);
COMMENT ON TABLE  ensayos.estudio IS 'Un estudio registrado en ClinicalTrials.gov con al menos una sede en México';
COMMENT ON COLUMN ensayos.estudio.fecha_inicio IS 'Si el registro trae solo YYYY-MM se usa el día 1';
COMMENT ON COLUMN ensayos.estudio.participantes IS 'Enrollment; NULL si no se reportó o era el centinela 999999';

-- ---------------------------------------------------------------------
-- Atributos multivaluados del estudio (cortes de Fagin: nct_id ↠ L)
-- ---------------------------------------------------------------------
CREATE TABLE ensayos.condicion (
    condicion_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre       text NOT NULL UNIQUE
);
COMMENT ON TABLE ensayos.condicion IS 'Enfermedad o condición estudiada (grafías unificadas)';

CREATE TABLE ensayos.estudio_condicion (
    nct_id       char(11) NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    condicion_id integer  NOT NULL REFERENCES ensayos.condicion (condicion_id),
    PRIMARY KEY (nct_id, condicion_id)
);

CREATE TABLE ensayos.intervencion (
    intervencion_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tipo_codigo     varchar(25) NOT NULL REFERENCES ensayos.tipo_intervencion (codigo),
    nombre          text        NOT NULL,
    CONSTRAINT uq_intervencion UNIQUE (tipo_codigo, nombre)   -- (estudio, nombre) no determina el tipo
);
COMMENT ON TABLE ensayos.intervencion IS 'Intervención evaluada: el par (tipo, nombre) es la unidad multivaluada';

CREATE TABLE ensayos.estudio_intervencion (
    nct_id          char(11) NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    intervencion_id integer  NOT NULL REFERENCES ensayos.intervencion (intervencion_id),
    PRIMARY KEY (nct_id, intervencion_id)
);

CREATE TABLE ensayos.estudio_colaborador (
    nct_id          char(11) NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    organizacion_id integer  NOT NULL REFERENCES ensayos.organizacion (organizacion_id),
    PRIMARY KEY (nct_id, organizacion_id)
);

CREATE TABLE ensayos.estudio_fase (
    nct_id      char(11)    NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    fase_codigo varchar(15) NOT NULL REFERENCES ensayos.fase (codigo),
    PRIMARY KEY (nct_id, fase_codigo)
);

CREATE TABLE ensayos.estudio_grupo_edad (
    nct_id       char(11)    NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    grupo_codigo varchar(12) NOT NULL REFERENCES ensayos.grupo_edad (codigo),
    PRIMARY KEY (nct_id, grupo_codigo)
);

CREATE TABLE ensayos.estudio_rol_enmascarado (
    nct_id  char(11)    NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    rol     varchar(20) NOT NULL CHECK (rol IN ('PARTICIPANT', 'CARE_PROVIDER', 'INVESTIGATOR', 'OUTCOMES_ASSESSOR')),
    PRIMARY KEY (nct_id, rol)
);
COMMENT ON TABLE ensayos.estudio_rol_enmascarado IS 'Quién está cegado (lista entre paréntesis de Masking)';

CREATE TABLE ensayos.identificador_secundario (
    nct_id         char(11) NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    identificador  text     NOT NULL,
    PRIMARY KEY (nct_id, identificador)
);
COMMENT ON TABLE ensayos.identificador_secundario IS 'Other IDs: números de protocolo del patrocinador, EudraCT, etc.';

CREATE TABLE ensayos.medida_resultado (
    nct_id       char(11)    NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    tipo         varchar(10) NOT NULL CHECK (tipo IN ('PRIMARIA', 'SECUNDARIA', 'OTRA')),
    orden        smallint    NOT NULL CHECK (orden > 0),
    descripcion  text        NOT NULL,
    PRIMARY KEY (nct_id, tipo, orden)
);
COMMENT ON TABLE ensayos.medida_resultado IS 'Medidas de resultado (texto atómico "medida, descripción, plazo")';

CREATE TABLE ensayos.documento (
    url        text     PRIMARY KEY,
    nct_id     char(11) NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    tipo       text     NOT NULL,
    etiqueta   text
);
COMMENT ON TABLE ensayos.documento IS 'Protocolos, planes de análisis y consentimientos publicados';

-- ---------------------------------------------------------------------
-- Sedes: generalización (sede) y especialización para México (sede_mexico)
-- ---------------------------------------------------------------------
CREATE TABLE ensayos.sede (
    sede_id      integer  GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    pais_id      smallint NOT NULL REFERENCES ensayos.pais (pais_id),
    descripcion  text     NOT NULL,
    CONSTRAINT uq_sede UNIQUE (pais_id, descripcion)
);
COMMENT ON TABLE  ensayos.sede IS 'Sede de un estudio en cualquier país';
COMMENT ON COLUMN ensayos.sede.descripcion IS 'Texto de la sede sin el país (institución, ciudad, estado, CP)';

CREATE TABLE ensayos.sede_mexico (
    sede_id        integer PRIMARY KEY REFERENCES ensayos.sede (sede_id) ON DELETE CASCADE,
    ciudad_id      integer NOT NULL REFERENCES ensayos.ciudad (ciudad_id),
    institucion    text,
    codigo_postal  char(5) CHECK (codigo_postal ~ '^\d{5}$')
);
COMMENT ON TABLE ensayos.sede_mexico IS
    'Especialización de sede para México: componentes estandarizados (institución, ciudad, CP)';

CREATE TABLE ensayos.estudio_sede (
    nct_id   char(11) NOT NULL REFERENCES ensayos.estudio (nct_id) ON DELETE CASCADE,
    sede_id  integer  NOT NULL REFERENCES ensayos.sede (sede_id),
    PRIMARY KEY (nct_id, sede_id)
);

-- ---------------------------------------------------------------------
-- Diccionario de datos dentro de la base (COMMENT ON COLUMN). De aquí lo
-- lee scripts/generar_er.py para escribir docs/diccionario_datos.md.
-- ---------------------------------------------------------------------
COMMENT ON COLUMN ensayos.estatus_estudio.codigo        IS 'Código de ClinicalTrials.gov (Overall Status)';
COMMENT ON COLUMN ensayos.estatus_estudio.descripcion   IS 'Descripción en español';
COMMENT ON COLUMN ensayos.estatus_estudio.es_activo     IS 'TRUE si el estudio sigue en marcha (por reclutar, reclutando o activo)';
COMMENT ON COLUMN ensayos.tipo_estudio.codigo           IS 'INTERVENTIONAL, OBSERVATIONAL o EXPANDED_ACCESS';
COMMENT ON COLUMN ensayos.clase_organizacion.codigo     IS 'Código de ClinicalTrials.gov (Funder Type)';
COMMENT ON COLUMN ensayos.fase.codigo                   IS 'EARLY_PHASE1, PHASE1 ... PHASE4 o NA (no aplica)';
COMMENT ON COLUMN ensayos.fase.orden                    IS 'Posición para ordenar las fases';
COMMENT ON COLUMN ensayos.grupo_edad.codigo             IS 'CHILD, ADULT u OLDER_ADULT';
COMMENT ON COLUMN ensayos.grupo_edad.edad_minima        IS 'Edad mínima del grupo, en años';
COMMENT ON COLUMN ensayos.grupo_edad.edad_maxima        IS 'Edad máxima del grupo, en años (NULL = sin límite)';
COMMENT ON COLUMN ensayos.tipo_intervencion.codigo      IS 'DRUG, DEVICE, BIOLOGICAL, PROCEDURE, ...';
COMMENT ON COLUMN ensayos.pais.pais_id                  IS 'Llave sustituta';
COMMENT ON COLUMN ensayos.pais.nombre                   IS 'Nombre en inglés, como lo publica ClinicalTrials.gov';
COMMENT ON COLUMN ensayos.entidad_federativa.clave      IS 'Clave geoestadística INEGI de dos dígitos (00 = no especificada)';
COMMENT ON COLUMN ensayos.entidad_federativa.nombre     IS 'Nombre oficial de la entidad';
COMMENT ON COLUMN ensayos.entidad_federativa.abreviatura IS 'Abreviatura usual (CDMX, JAL, NL, ...)';
COMMENT ON COLUMN ensayos.entidad_federativa.poblacion_2020 IS 'Población total, Censo de Población y Vivienda 2020 (INEGI)';
COMMENT ON COLUMN ensayos.ciudad.ciudad_id              IS 'Llave sustituta';
COMMENT ON COLUMN ensayos.ciudad.nombre                 IS 'Nombre estandarizado de la ciudad, municipio o alcaldía';
COMMENT ON COLUMN ensayos.organizacion.organizacion_id  IS 'Llave sustituta';
COMMENT ON COLUMN ensayos.organizacion.nombre           IS 'Nombre canónico (la grafía más frecuente de sus variantes)';
COMMENT ON COLUMN ensayos.estudio.nct_id                IS 'Identificador de ClinicalTrials.gov (NCT + 8 dígitos)';
COMMENT ON COLUMN ensayos.estudio.titulo                IS 'Título breve (Study Title)';
COMMENT ON COLUMN ensayos.estudio.acronimo              IS 'Sigla del estudio, si la tiene';
COMMENT ON COLUMN ensayos.estudio.resumen               IS 'Resumen breve (Brief Summary), con la codificación reparada';
COMMENT ON COLUMN ensayos.estudio.patrocinador_id       IS 'Patrocinador principal (Sponsor)';
COMMENT ON COLUMN ensayos.estudio.sexo                  IS 'Sexo de los participantes elegibles';
COMMENT ON COLUMN ensayos.estudio.asignacion            IS 'Study Design / Allocation';
COMMENT ON COLUMN ensayos.estudio.modelo_intervencion   IS 'Study Design / Intervention Model';
COMMENT ON COLUMN ensayos.estudio.enmascaramiento       IS 'Study Design / Masking (nivel de cegamiento)';
COMMENT ON COLUMN ensayos.estudio.proposito_principal   IS 'Study Design / Primary Purpose';
COMMENT ON COLUMN ensayos.estudio.modelo_observacional  IS 'Study Design / Observational Model (solo observacionales)';
COMMENT ON COLUMN ensayos.estudio.perspectiva_temporal  IS 'Study Design / Time Perspective (solo observacionales)';
COMMENT ON COLUMN ensayos.estudio.fecha_fin_primaria    IS 'Fin de la recolección de datos del desenlace primario';
COMMENT ON COLUMN ensayos.estudio.fecha_fin             IS 'Fin del estudio (Completion Date)';
COMMENT ON COLUMN ensayos.estudio.fecha_registro        IS 'Primera publicación del registro (First Posted)';
COMMENT ON COLUMN ensayos.estudio.fecha_resultados      IS 'Primera publicación de resultados (NULL = sin resultados)';
COMMENT ON COLUMN ensayos.estudio.fecha_actualizacion   IS 'Última actualización publicada';
COMMENT ON COLUMN ensayos.condicion.condicion_id        IS 'Llave sustituta';
COMMENT ON COLUMN ensayos.condicion.nombre              IS 'Nombre canónico de la condición';
COMMENT ON COLUMN ensayos.intervencion.intervencion_id  IS 'Llave sustituta';
COMMENT ON COLUMN ensayos.intervencion.nombre           IS 'Nombre canónico de la intervención';
COMMENT ON COLUMN ensayos.estudio_rol_enmascarado.rol   IS 'Rol cegado: participante, cuidador, investigador o evaluador';
COMMENT ON COLUMN ensayos.identificador_secundario.identificador IS 'Otro identificador del estudio (Other IDs)';
COMMENT ON COLUMN ensayos.medida_resultado.tipo         IS 'PRIMARIA, SECUNDARIA u OTRA';
COMMENT ON COLUMN ensayos.medida_resultado.orden        IS 'Posición de la medida en su lista original';
COMMENT ON COLUMN ensayos.medida_resultado.descripcion  IS 'Texto "medida, descripción, plazo"';
COMMENT ON COLUMN ensayos.documento.url                 IS 'URL del archivo en cdn.clinicaltrials.gov';
COMMENT ON COLUMN ensayos.documento.tipo                IS 'Protocolo, plan de análisis estadístico, consentimiento informado o combinación';
COMMENT ON COLUMN ensayos.documento.etiqueta            IS 'Etiqueta opcional del documento';
COMMENT ON COLUMN ensayos.sede.sede_id                  IS 'Llave sustituta';
COMMENT ON COLUMN ensayos.sede_mexico.institucion       IS 'Institución (NULL si la sede es genérica o anónima, p. ej. "Research Site")';
COMMENT ON COLUMN ensayos.sede_mexico.codigo_postal     IS 'Código postal de 5 dígitos, validado contra los prefijos de SEPOMEX';

-- Columnas que se repiten en varias tablas: un solo comentario por nombre
-- (SQL dinámico, deck "Programación en el motor con PL/pgSQL").
DO $$
DECLARE
    c record;
BEGIN
    FOR c IN
        SELECT cl.relname AS table_name, a.attname AS column_name,
               CASE a.attname
                   WHEN 'nct_id'          THEN 'Estudio (llave foránea a estudio)'
                   WHEN 'descripcion'     THEN 'Descripción en español'
                   WHEN 'condicion_id'    THEN 'Condición (llave foránea a condicion)'
                   WHEN 'intervencion_id' THEN 'Intervención (llave foránea a intervencion)'
                   WHEN 'organizacion_id' THEN 'Organización colaboradora (llave foránea a organizacion)'
                   WHEN 'fase_codigo'     THEN 'Fase (llave foránea a fase)'
                   WHEN 'grupo_codigo'    THEN 'Grupo de edad (llave foránea a grupo_edad)'
                   WHEN 'tipo_codigo'     THEN 'Tipo de intervención (llave foránea a tipo_intervencion)'
                   WHEN 'clave_entidad'   THEN 'Entidad federativa (llave foránea a entidad_federativa)'
                   WHEN 'pais_id'         THEN 'País (llave foránea a pais)'
                   WHEN 'ciudad_id'       THEN 'Ciudad (llave foránea a ciudad)'
                   WHEN 'sede_id'         THEN 'Sede (llave foránea a sede)'
                   WHEN 'estatus_codigo'  THEN 'Estado del estudio (llave foránea a estatus_estudio)'
                   WHEN 'tipo_estudio_codigo' THEN 'Tipo de estudio (llave foránea a tipo_estudio)'
               END AS texto
          FROM pg_attribute a
          JOIN pg_class cl ON cl.oid = a.attrelid
          JOIN pg_namespace n ON n.oid = cl.relnamespace
         WHERE n.nspname = 'ensayos' AND cl.relkind = 'r' AND a.attnum > 0 AND NOT a.attisdropped
           AND col_description(cl.oid, a.attnum) IS NULL
    LOOP
        IF c.texto IS NOT NULL THEN
            EXECUTE format('COMMENT ON COLUMN ensayos.%I.%I IS %L', c.table_name, c.column_name, c.texto);
        END IF;
    END LOOP;
END $$;
