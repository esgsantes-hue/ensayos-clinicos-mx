-- =====================================================================
-- 02_vistas.sql                       Extra · Vistas y vistas materializadas
-- Capa de lectura para el análisis y la API (deck "Vistas y vistas
-- materializadas"). Las vistas NO duplican datos: se recalculan al leerse.
-- La vista materializada sí guarda el resultado y se refresca con
-- REFRESH MATERIALIZED VIEW CONCURRENTLY (requiere un índice único).
-- =====================================================================

-- ---------------------------------------------------------------------
-- Área terapéutica de una condición (atributo ENRIQUECIDO por reglas).
-- La primera regla que coincide gana; el orden importa (p. ej. "retinopatía
-- diabética" es oftalmología antes que diabetes; COVID-19 va aparte).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION analisis.fn_area_terapeutica(condicion text)
RETURNS text
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
      WHEN c ~ 'covid|sars cov|coronavirus' THEN 'COVID-19'
      WHEN c ~ 'retinopath|macular|glaucoma|uveitis|dry eye|keratoconjunctivitis|keratoconus|cataract|myopia|presbyop|astigmat|ametrop|aphakia|pterygium|cornea|retin|ocular|ophthalm|conjunctivitis|blepharitis|vision' THEN 'Oftalmología'
      WHEN c ~ 'cancer|carcinoma|tumou?r|neoplasm|lymphoma|leukemia|leukaemia|myeloma|melanoma|sarcoma|glioma|glioblastoma|oncolog|metasta|blastoma|myelodysplastic|malignan|nsclc|sclc|myelofibrosis|polycythemia|myeloproliferative|thrombocythemia' THEN 'Oncología'
      WHEN c ~ 'diabet|insulin|glyc|glucose|t2d|t1d|obes|overweight|weight|dyslipid|cholesterol|hyperlipid|lipid|triglycerid|metabolic|fatty liver|nafld|nash|masld|mash|steatohepatitis|prediabet|thyroid|acromegaly|cushing|parathyroid|growth hormone|adrenal|vitamin|malnutrition|nutrition|diet|body composition|cachexia|hypogonadism' THEN 'Metabolismo, endocrino y nutrición'
      WHEN c ~ 'heart|cardi|coronary|myocard|hypertens|atrial|arrhythm|angina|thrombo|embolism|stroke|vascular|aortic|atheroscl|anticoag|venous|arterial|endothelial|ventricular|valve' THEN 'Cardiovascular'
      WHEN c ~ 'hiv|aids|immunodeficiency|hepatitis|influenza|tuberculosis|malaria|dengue|chikungunya|infection|infectious|bacter|fung|viral|virus|pneumonia|sepsis|septic|vaccin|immuniz|papilloma|hpv|mening|pneumococ|rotavirus|rsv|chagas|zika|herpes|zoster|varicella|chickenpox|candid|sexually transmitted|gonorrh|syphilis|diphtheria|tetanus|pertussis|polio|onychomycosis|leishman|cholera|typhoid' THEN 'Infecciosas y vacunas'
      WHEN c ~ 'asthma|copd|pulmonary|lung|bronch|respiratory|cystic fibrosis|rhinitis|rhinosinusitis|nasal polyp|sleep apnea|ards' THEN 'Respiratorias'
      WHEN c ~ 'arthritis|lupus|psoria|spondyl|crohn|colitis|inflammatory bowel|sjogren|vasculitis|scleros(is|ing) systemic|systemic sclerosis|scleroderma|gout|atopic|dermatitis|urticaria|hidradenitis|alopecia|vitiligo|autoimmun|eczema|myositis|dermatomyositis|connective tissue|rheumat|melasma|acne|skin|pemphig|hypereosinophilic|graft (versus|vs) host|sarcoidosis|behcet' THEN 'Inmunología, reumatología y dermatología'
      WHEN c ~ 'alzheimer|parkinson|epilep|seizure|migraine|headache|multiple sclerosis|neuropath|dementia|cognitive|cognition|schizo|depress|bipolar|anxiety|autism|adhd|attention deficit|psych|neuro|pain|insomnia|sleep|spinal muscular|duchenne|myasthenia|amyotrophic|cerebral palsy|spasticity|brain injury|head injury|spinal cord|substance|drug abuse|alcohol|smoking|tobacco|nicotine|addict|personality|tourette|eating disorder|binge|stress|dravet|lennox|huntington|ataxia' THEN 'Neurología y salud mental'
      WHEN c ~ 'kidney|renal|nephr|dialysis|hemodiafiltration|proteinuria|albuminuria|aki|hyperkalemia|urinary|bladder|prostat|urolog|incontinence|erectile' THEN 'Renal y urología'
      WHEN c ~ 'liver|cirrhosis|hepat|ascites|gastr|esophag|reflux|bowel|ulcer|pancrea|biliary|cholang|celiac|constipation|diarrh|dyspepsia|nausea|vomiting|microbiota|periodont|dental|oral|caries|gingiv' THEN 'Digestivo, hepático y bucal'
      WHEN c ~ 'pregnan|preeclampsia|labor|birth|postpartum|menopaus|endometrio|contracept|infertil|polycystic ovary|uterine|vaginal|cervical|breastfeed|preterm|ovarian insufficiency|menorrhagia|leiomyoma|abortion|neonat|newborn' THEN 'Salud de la mujer y perinatal'
      WHEN c ~ 'anemia|anaemia|hemophilia|haemophilia|sickle|thalass|thrombocytopenia|neutropenia|blood|platelet|von willebrand|iron deficiency|hemoglobinuria|bleeding|coagulation' THEN 'Hematología'
      WHEN c ~ 'osteopor|bone|fracture|osteoarthr|gonarthrosis|knee|hip|muscle|sarcopenia|tendin|back pain|fibromyalgia|musculoskeletal' THEN 'Músculo-esquelético'
      WHEN c ~ 'amyloid|lysosomal|mucopolysacchar|hunter|fabry|gaucher|pompe|genetic|inborn|down syndrome|rare disease|hereditary' THEN 'Enfermedades raras y genéticas'
      WHEN c ~ 'critical|intensive care|shock|fluid overload|anesthes|surgery|surgical|postoperative|burn|trauma|wound|bariatric|transplant|palliative' THEN 'Cirugía, anestesia y cuidados críticos'
      WHEN c ~ 'healthy|volunteer|bioequival|pharmacokinetic' THEN 'Voluntarios sanos y farmacocinética'
      ELSE 'Otras'
    END
    FROM (SELECT btrim(regexp_replace(lower(public.unaccent(condicion)), '[^a-z0-9]+', ' ', 'g')) AS c) x;
$$;

-- ---------------------------------------------------------------------
-- Vista: estudio con atributos enriquecidos (derivados de atributos naturales)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW analisis.v_estudio AS
WITH sedes AS (
    SELECT es.nct_id,
           count(*)                                         AS sedes_total,
           count(*) FILTER (WHERE p.nombre = 'Mexico')      AS sedes_mexico,
           count(DISTINCT p.pais_id)                        AS paises
      FROM ensayos.estudio_sede es
      JOIN ensayos.sede s USING (sede_id)
      JOIN ensayos.pais p USING (pais_id)
     GROUP BY es.nct_id
), fases AS (
    SELECT ef.nct_id, max(f.orden) FILTER (WHERE f.codigo <> 'NA') AS orden_max,
           string_agg(f.codigo, '/' ORDER BY f.orden) AS fases
      FROM ensayos.estudio_fase ef JOIN ensayos.fase f ON f.codigo = ef.fase_codigo
     GROUP BY ef.nct_id
)
SELECT e.nct_id,
       e.titulo,
       e.estatus_codigo,
       ee.es_activo,
       e.tipo_estudio_codigo,
       o.nombre                                                   AS patrocinador,
       coalesce(o.clase_codigo, 'UNKNOWN')                        AS clase_patrocinador,
       CASE WHEN o.clase_codigo = 'INDUSTRY' THEN 'Industria' ELSE 'No industria' END AS sector,
       e.participantes,
       e.fecha_inicio,
       extract(year FROM e.fecha_inicio)::int                    AS anio_inicio,
       e.fecha_registro,
       e.fecha_fin_primaria,
       e.fecha_fin,
       e.fecha_resultados,
       -- duración en meses (inicio -> fin del estudio)
       (extract(year FROM age(e.fecha_fin, e.fecha_inicio)) * 12
        + extract(month FROM age(e.fecha_fin, e.fecha_inicio)))::int AS duracion_meses,
       -- registro prospectivo: registrado a más tardar 30 días después de iniciar
       (e.fecha_registro <= e.fecha_inicio + 30)                 AS registro_prospectivo,
       (e.fecha_registro - e.fecha_inicio)                       AS dias_inicio_a_registro,
       (e.fecha_resultados IS NOT NULL)                          AS tiene_resultados,
       (e.fecha_resultados - e.fecha_fin_primaria)               AS dias_fin_a_resultados,
       (e.asignacion = 'RANDOMIZED')                             AS aleatorizado,
       (e.enmascaramiento IN ('DOUBLE', 'TRIPLE', 'QUADRUPLE'))  AS doble_ciego_o_mas,
       f.fases,
       CASE f.orden_max WHEN 1 THEN 'Fase 1 temprana' WHEN 2 THEN 'Fase 1' WHEN 3 THEN 'Fase 2'
                        WHEN 4 THEN 'Fase 3' WHEN 5 THEN 'Fase 4' ELSE 'Sin fase' END AS fase_mayor,
       s.sedes_total,
       s.sedes_mexico,
       s.paises,
       (s.paises > 1)                                            AS multinacional,
       round(100.0 * s.sedes_mexico / NULLIF(s.sedes_total, 0), 1) AS pct_sedes_mexico
  FROM ensayos.estudio e
  JOIN ensayos.estatus_estudio ee ON ee.codigo = e.estatus_codigo
  JOIN ensayos.organizacion o     ON o.organizacion_id = e.patrocinador_id
  LEFT JOIN sedes s USING (nct_id)
  LEFT JOIN fases f USING (nct_id);

COMMENT ON VIEW analisis.v_estudio IS 'Estudio con atributos enriquecidos para el análisis';

-- Vista: área terapéutica de cada estudio (un estudio puede tener varias).
CREATE OR REPLACE VIEW analisis.v_estudio_area AS
SELECT DISTINCT ec.nct_id, analisis.fn_area_terapeutica(c.nombre) AS area
  FROM ensayos.estudio_condicion ec
  JOIN ensayos.condicion c USING (condicion_id);

-- Vista: sedes en México con su geografía estandarizada.
CREATE OR REPLACE VIEW analisis.v_sede_mexico AS
SELECT es.nct_id, s.sede_id, m.institucion, c.nombre AS ciudad,
       ef.clave AS clave_entidad, ef.nombre AS entidad, m.codigo_postal,
       -- sede anonimizada por el patrocinador ("Research Site", "Investigational Site 484001")
       (m.institucion IS NULL
        OR m.institucion ~* '(research|investigat\w*|clinical|study|trial)\s+(site|center|centre)|^site\s|site number|local institution|administrative office|call center') AS anonimizada
  FROM ensayos.estudio_sede es
  JOIN ensayos.sede_mexico m USING (sede_id)
  JOIN ensayos.sede s USING (sede_id)
  JOIN ensayos.ciudad c USING (ciudad_id)
  JOIN ensayos.entidad_federativa ef ON ef.clave = c.clave_entidad;

-- ---------------------------------------------------------------------
-- Vista materializada: resumen por entidad federativa (para tableros y la
-- API). El índice único permite REFRESH ... CONCURRENTLY sin bloquear lecturas.
-- ---------------------------------------------------------------------
DROP MATERIALIZED VIEW IF EXISTS analisis.mv_resumen_entidad;
CREATE MATERIALIZED VIEW analisis.mv_resumen_entidad AS
SELECT ef.clave,
       ef.nombre                                         AS entidad,
       ef.poblacion_2020,
       count(DISTINCT v.nct_id)                          AS estudios,
       count(*)                                          AS participaciones_sede,
       count(DISTINCT v.sede_id)                         AS sedes,
       round(1e6 * count(DISTINCT v.nct_id) / NULLIF(ef.poblacion_2020, 0), 1) AS estudios_por_millon_hab
  FROM ensayos.entidad_federativa ef
  LEFT JOIN analisis.v_sede_mexico v ON v.clave_entidad = ef.clave
 GROUP BY ef.clave, ef.nombre, ef.poblacion_2020;

CREATE UNIQUE INDEX ux_mv_resumen_entidad ON analisis.mv_resumen_entidad (clave);
COMMENT ON MATERIALIZED VIEW analisis.mv_resumen_entidad IS
    'Estudios y sedes por entidad; refrescar con REFRESH MATERIALIZED VIEW CONCURRENTLY';

REFRESH MATERIALIZED VIEW CONCURRENTLY analisis.mv_resumen_entidad;
