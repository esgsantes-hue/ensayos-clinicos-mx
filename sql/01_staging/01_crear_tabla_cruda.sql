-- =====================================================================
-- 01_crear_tabla_cruda.sql                      Etapa 2: carga preliminar
-- Tabla de staging que replica 1:1 las 30 columnas del CSV descargado de
-- ClinicalTrials.gov. TODO es texto: no se convierte ni se corrige nada en
-- la carga, para poder explorar los datos tal como llegan. La conversión de
-- tipos y la limpieza ocurren después, en sql/03_limpieza, solo con SQL.
-- =====================================================================
DROP TABLE IF EXISTS staging.ctg_crudo CASCADE;

CREATE TABLE staging.ctg_crudo (
    fila_id                     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nct_number                  text,  -- "NCT Number"
    study_title                 text,  -- "Study Title"
    study_url                   text,  -- "Study URL"
    acronym                     text,  -- "Acronym"
    study_status                text,  -- "Study Status"
    brief_summary               text,  -- "Brief Summary"
    study_results               text,  -- "Study Results"
    conditions                  text,  -- "Conditions"            (lista con |)
    interventions               text,  -- "Interventions"         (lista con |, TIPO: nombre)
    primary_outcome_measures    text,  -- "Primary Outcome Measures"   (lista con |)
    secondary_outcome_measures  text,  -- "Secondary Outcome Measures" (lista con |)
    other_outcome_measures      text,  -- "Other Outcome Measures"     (lista con |)
    sponsor                     text,  -- "Sponsor"
    collaborators               text,  -- "Collaborators"         (lista con |)
    sex                         text,  -- "Sex"
    age                         text,  -- "Age"                   (lista con ", ")
    phases                      text,  -- "Phases"                (lista con |)
    enrollment                  text,  -- "Enrollment"
    funder_type                 text,  -- "Funder Type"
    study_type                  text,  -- "Study Type"
    study_design                text,  -- "Study Design"          (pares clave: valor con " | ")
    other_ids                   text,  -- "Other IDs"             (lista con |)
    start_date                  text,  -- "Start Date"            (YYYY-MM o YYYY-MM-DD)
    primary_completion_date     text,  -- "Primary Completion Date"
    completion_date             text,  -- "Completion Date"
    first_posted                text,  -- "First Posted"
    results_first_posted        text,  -- "Results First Posted"
    last_update_posted          text,  -- "Last Update Posted"
    locations                   text,  -- "Locations"             (lista con |, partes con ", ")
    study_documents             text   -- "Study Documents"       (lista con |)
);

COMMENT ON TABLE staging.ctg_crudo IS
    'CSV original de ClinicalTrials.gov (API v2, filtro AREA[LocationCountry]Mexico), sin transformar';
