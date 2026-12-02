-- =====================================================================
-- 05_validacion_sin_perdida.sql                    Etapa 3 · Normalización
-- Prueba de que la descomposición es SIN PÉRDIDA (lossless join):
--   r = π_U1(r) ⋈ ... ⋈ π_Uk(r)         (deck Def. 6.2; Abiteboul et al.,
--   Teorema 11.2.3: la descomposición R es sin pérdida sii Σ ⊨ ⋈[R]).
-- La contención r ⊆ ⋈ siempre vale (deck Lema 6.3); falta comprobar que la
-- unión natural NO inventa filas. Técnica del curso: reconstruir con JOIN
-- y comparar con EXCEPT en los dos sentidos. Cada fila debe dar 0 y 0.
-- La relación universal limpia se representa por sus componentes
-- (estudio_limpio y las listas l_*): por el teorema de Fagin, la universal
-- es la unión natural de esos componentes por nct_id.
-- =====================================================================
WITH
-- 1) Atributos monovaluados: estudio ⋈ organizacion (corte de Heath)
rec_estudio AS (
    SELECT e.nct_id, e.titulo, e.acronimo, e.resumen, e.estatus_codigo AS estatus,
           e.tipo_estudio_codigo AS tipo_estudio, o.nombre AS patrocinador,
           o.clase_codigo AS clase_patrocinador, e.sexo, e.participantes, e.asignacion,
           e.modelo_intervencion, e.enmascaramiento, e.proposito_principal,
           e.modelo_observacional, e.perspectiva_temporal, e.fecha_inicio,
           e.fecha_fin_primaria, e.fecha_fin, e.fecha_registro, e.fecha_resultados,
           e.fecha_actualizacion
      FROM ensayos.estudio e JOIN ensayos.organizacion o ON o.organizacion_id = e.patrocinador_id
),
org_estudio AS (
    SELECT nct_id, titulo, acronimo, resumen, estatus, tipo_estudio, patrocinador,
           clase_patrocinador, sexo, participantes, asignacion, modelo_intervencion,
           enmascaramiento, proposito_principal, modelo_observacional, perspectiva_temporal,
           fecha_inicio, fecha_fin_primaria, fecha_fin, fecha_registro, fecha_resultados,
           fecha_actualizacion
      FROM staging.estudio_limpio
),
-- 2) Sedes: estudio_sede ⋈ sede ⋈ pais  y  sede_mexico ⋈ ciudad ⋈ entidad
rec_sede AS (
    SELECT es.nct_id, NULLIF(p.nombre, '(No especificado)') AS pais, s.descripcion
      FROM ensayos.estudio_sede es
      JOIN ensayos.sede s USING (sede_id)
      JOIN ensayos.pais p USING (pais_id)
),
rec_sede_mx AS (
    SELECT s.descripcion, m.institucion,
           NULLIF(c.nombre, '(no especificada)') AS ciudad, c.clave_entidad, m.codigo_postal AS cp
      FROM ensayos.sede_mexico m
      JOIN ensayos.sede s USING (sede_id)
      JOIN ensayos.ciudad c USING (ciudad_id)
),
comparaciones AS (
    SELECT 'estudio ⋈ organizacion' AS componente,
           (SELECT count(*) FROM (SELECT * FROM rec_estudio EXCEPT SELECT * FROM org_estudio) a) AS filas_inventadas,
           (SELECT count(*) FROM (SELECT * FROM org_estudio EXCEPT SELECT * FROM rec_estudio) b) AS filas_perdidas
    UNION ALL
    SELECT 'estudio_condicion ⋈ condicion',
           (SELECT count(*) FROM (SELECT ec.nct_id, c.nombre FROM ensayos.estudio_condicion ec JOIN ensayos.condicion c USING (condicion_id)
                                  EXCEPT SELECT nct_id, condicion FROM staging.l_condicion) a),
           (SELECT count(*) FROM (SELECT nct_id, condicion FROM staging.l_condicion
                                  EXCEPT SELECT ec.nct_id, c.nombre FROM ensayos.estudio_condicion ec JOIN ensayos.condicion c USING (condicion_id)) b)
    UNION ALL
    SELECT 'estudio_intervencion ⋈ intervencion',
           (SELECT count(*) FROM (SELECT ei.nct_id, i.tipo_codigo, i.nombre FROM ensayos.estudio_intervencion ei JOIN ensayos.intervencion i USING (intervencion_id)
                                  EXCEPT SELECT nct_id, tipo, nombre FROM staging.l_intervencion) a),
           (SELECT count(*) FROM (SELECT nct_id, tipo, nombre FROM staging.l_intervencion
                                  EXCEPT SELECT ei.nct_id, i.tipo_codigo, i.nombre FROM ensayos.estudio_intervencion ei JOIN ensayos.intervencion i USING (intervencion_id)) b)
    UNION ALL
    SELECT 'estudio_colaborador ⋈ organizacion',
           (SELECT count(*) FROM (SELECT ec.nct_id, o.nombre FROM ensayos.estudio_colaborador ec JOIN ensayos.organizacion o USING (organizacion_id)
                                  EXCEPT SELECT nct_id, organizacion FROM staging.l_colaborador) a),
           (SELECT count(*) FROM (SELECT nct_id, organizacion FROM staging.l_colaborador
                                  EXCEPT SELECT ec.nct_id, o.nombre FROM ensayos.estudio_colaborador ec JOIN ensayos.organizacion o USING (organizacion_id)) b)
    UNION ALL
    SELECT 'estudio_fase',
           (SELECT count(*) FROM (SELECT nct_id, fase_codigo FROM ensayos.estudio_fase EXCEPT SELECT nct_id, fase FROM staging.l_fase) a),
           (SELECT count(*) FROM (SELECT nct_id, fase FROM staging.l_fase EXCEPT SELECT nct_id, fase_codigo FROM ensayos.estudio_fase) b)
    UNION ALL
    SELECT 'estudio_grupo_edad',
           (SELECT count(*) FROM (SELECT nct_id, grupo_codigo FROM ensayos.estudio_grupo_edad EXCEPT SELECT nct_id, grupo_edad FROM staging.l_grupo_edad) a),
           (SELECT count(*) FROM (SELECT nct_id, grupo_edad FROM staging.l_grupo_edad EXCEPT SELECT nct_id, grupo_codigo FROM ensayos.estudio_grupo_edad) b)
    UNION ALL
    SELECT 'estudio_rol_enmascarado',
           (SELECT count(*) FROM (SELECT nct_id, rol FROM ensayos.estudio_rol_enmascarado EXCEPT SELECT nct_id, rol FROM staging.l_rol_enmascarado) a),
           (SELECT count(*) FROM (SELECT nct_id, rol FROM staging.l_rol_enmascarado EXCEPT SELECT nct_id, rol FROM ensayos.estudio_rol_enmascarado) b)
    UNION ALL
    SELECT 'identificador_secundario',
           (SELECT count(*) FROM (SELECT nct_id, identificador FROM ensayos.identificador_secundario EXCEPT SELECT nct_id, identificador FROM staging.l_otro_id) a),
           (SELECT count(*) FROM (SELECT nct_id, identificador FROM staging.l_otro_id EXCEPT SELECT nct_id, identificador FROM ensayos.identificador_secundario) b)
    UNION ALL
    SELECT 'medida_resultado',
           (SELECT count(*) FROM (SELECT nct_id, tipo, orden, descripcion FROM ensayos.medida_resultado EXCEPT SELECT nct_id, tipo, orden, descripcion FROM staging.l_medida) a),
           (SELECT count(*) FROM (SELECT nct_id, tipo, orden, descripcion FROM staging.l_medida EXCEPT SELECT nct_id, tipo, orden, descripcion FROM ensayos.medida_resultado) b)
    UNION ALL
    SELECT 'documento',
           (SELECT count(*) FROM (SELECT nct_id, tipo, etiqueta, url FROM ensayos.documento EXCEPT SELECT nct_id, tipo, etiqueta, url FROM staging.l_documento) a),
           (SELECT count(*) FROM (SELECT nct_id, tipo, etiqueta, url FROM staging.l_documento EXCEPT SELECT nct_id, tipo, etiqueta, url FROM ensayos.documento) b)
    UNION ALL
    SELECT 'estudio_sede ⋈ sede ⋈ pais',
           (SELECT count(*) FROM (SELECT * FROM rec_sede EXCEPT SELECT nct_id, pais, descripcion FROM staging.l_sede) a),
           (SELECT count(*) FROM (SELECT nct_id, pais, descripcion FROM staging.l_sede EXCEPT SELECT * FROM rec_sede) b)
    UNION ALL
    SELECT 'sede_mexico ⋈ ciudad ⋈ entidad_federativa',
           (SELECT count(*) FROM (SELECT * FROM rec_sede_mx EXCEPT SELECT descripcion, institucion, ciudad, clave_entidad, cp FROM staging.sede_mx_parseada) a),
           (SELECT count(*) FROM (SELECT descripcion, institucion, ciudad, clave_entidad, cp FROM staging.sede_mx_parseada EXCEPT SELECT * FROM rec_sede_mx) b)
)
SELECT componente, filas_inventadas, filas_perdidas,
       CASE WHEN filas_inventadas = 0 AND filas_perdidas = 0 THEN 'sin pérdida' ELSE 'REVISAR' END AS resultado
  FROM comparaciones;

-- ---------------------------------------------------------------------
-- Redundancia eliminada: hechos que antes se repetían por fila
-- ---------------------------------------------------------------------
SELECT 'clase del patrocinador' AS hecho,
       (SELECT count(*) FROM staging.estudio_limpio)          AS copias_en_tabla_plana,
       (SELECT count(*) FROM ensayos.organizacion
         WHERE clase_codigo IS NOT NULL)                       AS copias_en_4nf
UNION ALL
SELECT 'nombre de la condición',
       (SELECT count(*) FROM staging.l_condicion),
       (SELECT count(*) FROM ensayos.condicion)
UNION ALL
SELECT 'nombre de la intervención (tipo + nombre)',
       (SELECT count(*) FROM staging.l_intervencion),
       (SELECT count(*) FROM ensayos.intervencion)
UNION ALL
SELECT 'texto de la sede',
       (SELECT count(*) FROM staging.l_sede),
       (SELECT count(*) FROM ensayos.sede)
UNION ALL
SELECT 'ciudad y entidad de cada sede mexicana',
       (SELECT count(*) FROM staging.l_sede WHERE pais = 'Mexico'),
       (SELECT count(*) FROM ensayos.ciudad);
