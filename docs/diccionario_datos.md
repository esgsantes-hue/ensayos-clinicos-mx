# Diccionario de datos del esquema normalizado (`ensayos`)

Generado por `scripts/generar_er.py` a partir del catálogo de PostgreSQL (`COMMENT ON`, tipos, llaves
y restricciones de `sql/04_normalizacion/03_ddl_esquema_normalizado.sql`). El diccionario del CSV
original está en la sección 1 del README.

25 tablas · 999,428 renglones.

## Catálogos de dominio

### `estatus_estudio`

Estado general del estudio (Overall Status). **14 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `codigo` | varchar(30) | no | PK | Código de ClinicalTrials.gov (Overall Status) |
| `descripcion` | text | no | UK | Descripción en español |
| `es_activo` | bool | no |  | TRUE si el estudio sigue en marcha (por reclutar, reclutando o activo) |

Restricciones: `estatus_estudio_descripcion_key`: `UNIQUE (descripcion)`

### `tipo_estudio`

Intervencional, observacional o acceso ampliado. **3 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `codigo` | varchar(20) | no | PK | INTERVENTIONAL, OBSERVATIONAL o EXPANDED_ACCESS |
| `descripcion` | text | no | UK | Descripción en español |

Restricciones: `tipo_estudio_descripcion_key`: `UNIQUE (descripcion)`

### `clase_organizacion`

Clase de organización (Funder Type / Agency Class). **9 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `codigo` | varchar(12) | no | PK | Código de ClinicalTrials.gov (Funder Type) |
| `descripcion` | text | no | UK | Descripción en español |

Restricciones: `clase_organizacion_descripcion_key`: `UNIQUE (descripcion)`

### `fase`

Fase clínica del estudio. **6 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `codigo` | varchar(15) | no | PK | EARLY_PHASE1, PHASE1 ... PHASE4 o NA (no aplica) |
| `descripcion` | text | no | UK | Descripción en español |
| `orden` | smallint | no | UK | Posición para ordenar las fases |

Restricciones: `fase_descripcion_key`: `UNIQUE (descripcion)` · `fase_orden_key`: `UNIQUE (orden)`

### `grupo_edad`

Grupos de edad estándar de ClinicalTrials.gov. **3 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `codigo` | varchar(12) | no | PK | CHILD, ADULT u OLDER_ADULT |
| `descripcion` | text | no | UK | Descripción en español |
| `edad_minima` | smallint | no |  | Edad mínima del grupo, en años |
| `edad_maxima` | smallint | sí |  | Edad máxima del grupo, en años (NULL = sin límite) |

Restricciones: `grupo_edad_check`: `CHECK (((edad_maxima IS NULL) OR (edad_maxima >= edad_minima)))` · `grupo_edad_descripcion_key`: `UNIQUE (descripcion)` · `grupo_edad_edad_minima_check`: `CHECK ((edad_minima >= 0))`

### `tipo_intervencion`

Tipo de intervención (fármaco, dispositivo, ...). **11 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `codigo` | varchar(25) | no | PK | DRUG, DEVICE, BIOLOGICAL, PROCEDURE, ... |
| `descripcion` | text | no | UK | Descripción en español |

Restricciones: `tipo_intervencion_descripcion_key`: `UNIQUE (descripcion)`

## Estudio y organizaciones

### `estudio`

Un estudio registrado en ClinicalTrials.gov con al menos una sede en México. **5,884 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | PK | Identificador de ClinicalTrials.gov (NCT + 8 dígitos) |
| `titulo` | text | no |  | Título breve (Study Title) |
| `acronimo` | text | sí |  | Sigla del estudio, si la tiene |
| `resumen` | text | no |  | Resumen breve (Brief Summary), con la codificación reparada |
| `estatus_codigo` | varchar(30) | no | FK → `estatus_estudio` | Estado del estudio (llave foránea a estatus_estudio) |
| `tipo_estudio_codigo` | varchar(20) | no | FK → `tipo_estudio` | Tipo de estudio (llave foránea a tipo_estudio) |
| `patrocinador_id` | int | no | FK → `organizacion` | Patrocinador principal (Sponsor) |
| `sexo` | varchar(6) | no |  | Sexo de los participantes elegibles |
| `participantes` | int | sí |  | Enrollment; NULL si no se reportó o era el centinela 999999 |
| `asignacion` | varchar(15) | sí |  | Study Design / Allocation |
| `modelo_intervencion` | varchar(15) | sí |  | Study Design / Intervention Model |
| `enmascaramiento` | varchar(10) | sí |  | Study Design / Masking (nivel de cegamiento) |
| `proposito_principal` | varchar(25) | sí |  | Study Design / Primary Purpose |
| `modelo_observacional` | varchar(25) | sí |  | Study Design / Observational Model (solo observacionales) |
| `perspectiva_temporal` | varchar(15) | sí |  | Study Design / Time Perspective (solo observacionales) |
| `fecha_inicio` | date | sí |  | Si el registro trae solo YYYY-MM se usa el día 1 |
| `fecha_fin_primaria` | date | sí |  | Fin de la recolección de datos del desenlace primario |
| `fecha_fin` | date | sí |  | Fin del estudio (Completion Date) |
| `fecha_registro` | date | no |  | Primera publicación del registro (First Posted) |
| `fecha_resultados` | date | sí |  | Primera publicación de resultados (NULL = sin resultados) |
| `fecha_actualizacion` | date | no |  | Última actualización publicada |

Restricciones: `ck_estudio_actualizacion`: `CHECK ((fecha_actualizacion >= fecha_registro))` · `ck_estudio_fin_vs_inicio`: `CHECK ((fecha_fin >= fecha_inicio))` · `ck_estudio_primaria_vs_fin`: `CHECK ((fecha_fin_primaria <= fecha_fin))` · `ck_estudio_resultados`: `CHECK ((fecha_resultados >= fecha_registro))` · `estudio_asignacion_check`: `CHECK (((asignacion)::text = ANY ((ARRAY['RANDOMIZED'::character varying, 'NON_RANDOMIZED'::character varying, 'NA'::character varying])::text[])))` · `estudio_enmascaramiento_check`: `CHECK (((enmascaramiento)::text = ANY ((ARRAY['NONE'::character varying, 'SINGLE'::character varying, 'DOUBLE'::character varying, 'TRIPLE'::character varying, 'QUADRUPLE'::character varying])::text[])))` · `estudio_modelo_intervencion_check`: `CHECK (((modelo_intervencion)::text = ANY ((ARRAY['SINGLE_GROUP'::character varying, 'PARALLEL'::character varying, 'CROSSOVER'::character varying, 'FACTORIAL'::character varying, 'SEQUENTIAL'::character varying])::text[])))` · `estudio_modelo_observacional_check`: `CHECK (((modelo_observacional)::text = ANY ((ARRAY['COHORT'::character varying, 'CASE_CONTROL'::character varying, 'CASE_ONLY'::character varying, 'CASE_CROSSOVER'::character varying, 'ECOLOGIC_OR_COMMUNITY'::character varying, 'FAMILY_BASED'::character varying, 'DEFINED_POPULATION'::character varying, 'NATURAL_HISTORY'::character varying, 'OTHER'::character varying])::text[])))` · `estudio_nct_id_check`: `CHECK ((nct_id ~ '^NCT\d{8}$'::text))` · `estudio_participantes_check`: `CHECK ((participantes >= 0))` · `estudio_perspectiva_temporal_check`: `CHECK (((perspectiva_temporal)::text = ANY ((ARRAY['RETROSPECTIVE'::character varying, 'PROSPECTIVE'::character varying, 'CROSS_SECTIONAL'::character varying, 'OTHER'::character varying])::text[])))` · `estudio_proposito_principal_check`: `CHECK (((proposito_principal)::text = ANY ((ARRAY['TREATMENT'::character varying, 'PREVENTION'::character varying, 'DIAGNOSTIC'::character varying, 'ECT'::character varying, 'SUPPORTIVE_CARE'::character varying, 'SCREENING'::character varying, 'HEALTH_SERVICES_RESEARCH'::character varying, 'BASIC_SCIENCE'::character varying, 'DEVICE_FEASIBILITY'::character varying, 'OTHER'::character varying])::text[])))` · `estudio_sexo_check`: `CHECK (((sexo)::text = ANY ((ARRAY['ALL'::character varying, 'FEMALE'::character varying, 'MALE'::character varying])::text[])))`

### `organizacion`

Patrocinadores y colaboradores (corte de Heath por patrocinador -> clase). **1,819 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `organizacion_id` | int | no | PK | Llave sustituta |
| `nombre` | text | no | UK | Nombre canónico (la grafía más frecuente de sus variantes) |
| `clase_codigo` | varchar(12) | sí | FK → `clase_organizacion` | NULL si la organización solo aparece como colaboradora |

Restricciones: `organizacion_nombre_key`: `UNIQUE (nombre)`

## Listas del estudio (cortes de Fagin)

### `condicion`

Enfermedad o condición estudiada (grafías unificadas). **3,730 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `condicion_id` | int | no | PK | Llave sustituta |
| `nombre` | text | no | UK | Nombre canónico de la condición |

Restricciones: `condicion_nombre_key`: `UNIQUE (nombre)`

### `estudio_condicion`

. **9,351 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | FK, PK → `estudio` | Estudio (llave foránea a estudio) |
| `condicion_id` | int | no | FK, PK → `condicion` | Condición (llave foránea a condicion) |

### `intervencion`

Intervención evaluada: el par (tipo, nombre) es la unidad multivaluada. **6,965 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `intervencion_id` | int | no | PK | Llave sustituta |
| `tipo_codigo` | varchar(25) | no | FK, UK → `tipo_intervencion` | Tipo de intervención (llave foránea a tipo_intervencion) |
| `nombre` | text | no | UK | Nombre canónico de la intervención |

Restricciones: `uq_intervencion`: `UNIQUE (tipo_codigo, nombre)`

### `estudio_intervencion`

. **13,043 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | FK, PK → `estudio` | Estudio (llave foránea a estudio) |
| `intervencion_id` | int | no | FK, PK → `intervencion` | Intervención (llave foránea a intervencion) |

### `estudio_colaborador`

. **2,319 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | FK, PK → `estudio` | Estudio (llave foránea a estudio) |
| `organizacion_id` | int | no | FK, PK → `organizacion` | Organización colaboradora (llave foránea a organizacion) |

### `estudio_fase`

. **5,473 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | FK, PK → `estudio` | Estudio (llave foránea a estudio) |
| `fase_codigo` | varchar(15) | no | FK, PK → `fase` | Fase (llave foránea a fase) |

### `estudio_grupo_edad`

. **11,136 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | FK, PK → `estudio` | Estudio (llave foránea a estudio) |
| `grupo_codigo` | varchar(12) | no | FK, PK → `grupo_edad` | Grupo de edad (llave foránea a grupo_edad) |

### `estudio_rol_enmascarado`

Quién está cegado (lista entre paréntesis de Masking). **8,752 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | FK, PK → `estudio` | Estudio (llave foránea a estudio) |
| `rol` | varchar(20) | no | PK | Rol cegado: participante, cuidador, investigador o evaluador |

Restricciones: `estudio_rol_enmascarado_rol_check`: `CHECK (((rol)::text = ANY ((ARRAY['PARTICIPANT'::character varying, 'CARE_PROVIDER'::character varying, 'INVESTIGATOR'::character varying, 'OUTCOMES_ASSESSOR'::character varying])::text[])))`

### `identificador_secundario`

Other IDs: números de protocolo del patrocinador, EudraCT, etc.. **10,188 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | FK, PK → `estudio` | Estudio (llave foránea a estudio) |
| `identificador` | text | no | PK | Otro identificador del estudio (Other IDs) |

### `medida_resultado`

Medidas de resultado (texto atómico "medida, descripción, plazo"). **64,111 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | FK, PK → `estudio` | Estudio (llave foránea a estudio) |
| `tipo` | varchar(10) | no | PK | PRIMARIA, SECUNDARIA u OTRA |
| `orden` | smallint | no | PK | Posición de la medida en su lista original |
| `descripcion` | text | no |  | Texto "medida, descripción, plazo" |

Restricciones: `medida_resultado_orden_check`: `CHECK ((orden > 0))` · `medida_resultado_tipo_check`: `CHECK (((tipo)::text = ANY ((ARRAY['PRIMARIA'::character varying, 'SECUNDARIA'::character varying, 'OTRA'::character varying])::text[])))`

### `documento`

Protocolos, planes de análisis y consentimientos publicados. **2,422 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `url` | text | no | PK | URL del archivo en cdn.clinicaltrials.gov |
| `nct_id` | char(11) | no | FK → `estudio` | Estudio (llave foránea a estudio) |
| `tipo` | text | no |  | Protocolo, plan de análisis estadístico, consentimiento informado o combinación |
| `etiqueta` | text | sí |  | Etiqueta opcional del documento |

## Sedes y geografía

### `sede`

Sede de un estudio en cualquier país. **305,309 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `sede_id` | int | no | PK | Llave sustituta |
| `pais_id` | smallint | no | FK, UK → `pais` | País (llave foránea a pais) |
| `descripcion` | text | no | UK | Texto de la sede sin el país (institución, ciudad, estado, CP) |

Restricciones: `uq_sede`: `UNIQUE (pais_id, descripcion)`

### `sede_mexico`

Especialización de sede para México: componentes estandarizados (institución, ciudad, CP). **11,468 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `sede_id` | int | no | FK, PK → `sede` | Sede (llave foránea a sede) |
| `ciudad_id` | int | no | FK → `ciudad` | Ciudad (llave foránea a ciudad) |
| `institucion` | text | sí |  | Institución (NULL si la sede es genérica o anónima, p. ej. "Research Site") |
| `codigo_postal` | char(5) | sí |  | Código postal de 5 dígitos, validado contra los prefijos de SEPOMEX |

Restricciones: `sede_mexico_codigo_postal_check`: `CHECK ((codigo_postal ~ '^\d{5}$'::text))`

### `estudio_sede`

. **537,030 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `nct_id` | char(11) | no | FK, PK → `estudio` | Estudio (llave foránea a estudio) |
| `sede_id` | int | no | FK, PK → `sede` | Sede (llave foránea a sede) |

### `pais`

Países de las sedes (nombres como los publica ClinicalTrials.gov). **155 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `pais_id` | smallint | no | PK | Llave sustituta |
| `nombre` | text | no | UK | Nombre en inglés, como lo publica ClinicalTrials.gov |

Restricciones: `pais_nombre_key`: `UNIQUE (nombre)`

### `entidad_federativa`

Entidades federativas (clave INEGI); 00 = no especificada. Población: Censo 2020. **33 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `clave` | char(2) | no | PK | Clave geoestadística INEGI de dos dígitos (00 = no especificada) |
| `nombre` | text | no | UK | Nombre oficial de la entidad |
| `abreviatura` | varchar(5) | no | UK | Abreviatura usual (CDMX, JAL, NL, ...) |
| `poblacion_2020` | int | sí |  | Población total, Censo de Población y Vivienda 2020 (INEGI) |

Restricciones: `entidad_federativa_abreviatura_key`: `UNIQUE (abreviatura)` · `entidad_federativa_clave_check`: `CHECK ((clave ~ '^\d{2}$'::text))` · `entidad_federativa_nombre_key`: `UNIQUE (nombre)` · `entidad_federativa_poblacion_2020_check`: `CHECK ((poblacion_2020 > 0))`

### `ciudad`

Ciudades de México; se identifican por (entidad, nombre). **194 renglones.**

| Columna | Tipo | Nulo | Llave | Descripción |
| --- | --- | --- | --- | --- |
| `ciudad_id` | int | no | PK | Llave sustituta |
| `clave_entidad` | char(2) | no | FK, UK → `entidad_federativa` | Entidad federativa (llave foránea a entidad_federativa) |
| `nombre` | text | no | UK | Nombre estandarizado de la ciudad, municipio o alcaldía |

Restricciones: `uq_ciudad`: `UNIQUE (clave_entidad, nombre)`
