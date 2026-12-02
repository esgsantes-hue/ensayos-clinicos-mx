# Normalización hasta 4NF: derivación completa

Este documento detalla la sección 4 del [README](../README.md). La numeración de definiciones, teoremas y algoritmos
es la del deck del curso *Normalización*; las páginas son de Abiteboul, Hull y Vianu, *Foundations of Databases*
(1995), abreviado AHV. Los scripts están en [`sql/04_normalizacion/`](../sql/04_normalizacion/) y su salida en
[`docs/resultados/norm_*.txt`](resultados/).

## 1. Punto de partida: la relación universal en 1NF

El CSV tiene 30 columnas, pero no está en 1NF tal como lo usaríamos: 10 columnas guardan listas (`Conditions`,
`Interventions`, `Collaborators`, `Phases`, `Age`, `Other IDs`, las tres de medidas de resultado, `Study Documents` y
`Locations`) y `Study Design` guarda seis valores en un texto. Un valor es atómico si la base lo usa como un solo valor
de su dominio (deck, parte 7), y aquí necesitamos buscar, contar y unir por cada condición, sede o fase.

Tras la limpieza (sección 3 del README), cada valor es atómico. La relación universal `U` (supuesto *pure URA*, AHV
§11.2, p. 252) tiene estos atributos:

| Grupo | Atributos |
| --- | --- |
| `S`: del estudio | `nct_id`, `titulo`, `acronimo`, `resumen`, `estatus`, `tipo_estudio`, `patrocinador`, `sexo`, `participantes`, `asignacion`, `modelo_intervencion`, `enmascaramiento`, `proposito`, `modelo_observacional`, `perspectiva`, `fecha_inicio`, `fecha_fin_primaria`, `fecha_fin`, `fecha_registro`, `fecha_resultados`, `fecha_actualizacion` |
| del patrocinador | `clase_patrocinador` |
| `L1` | `condicion` |
| `L2` | `int_tipo`, `int_nombre` |
| `L3` | `colaborador` |
| `L4` | `fase` |
| `L5` | `grupo_edad` |
| `L6` | `rol_cegado` |
| `L7` | `otro_id` |
| `L8` | `med_tipo`, `med_orden`, `med_descripcion` |
| `L9` | `doc_url`, `doc_tipo`, `doc_etiqueta` |
| `L10` | `sede_pais`, `sede_descripcion`, `sede_institucion`, `sede_ciudad`, `sede_entidad`, `sede_cp`, `ent_nombre`, `ent_abreviatura`, `ent_poblacion` |

Una tupla de `U` combina un elemento de cada lista del mismo estudio; una lista vacía aporta un nulo. Por eso el tamaño
de `U` es la suma, sobre los estudios, del producto del tamaño de sus listas:

```
|U| = Σ_estudios Π_i max(1, |L_i|) ≈ 1.04 × 10⁹ tuplas      (peor estudio: NCT04518410, 4.06 × 10⁸)
```

El conteo está en [`02_dependencias_multivaluadas.sql`](../sql/04_normalizacion/02_dependencias_multivaluadas.sql).
Contra los 5,884 renglones del CSV, la tabla atomizada no es viable: es la explosión que provocan las listas
independientes, y la razón de llegar a 4NF.

## 2. Las reglas del esquema

### 2.1 Dependencias funcionales (Σ_F)

Las dependencias se deciden con el negocio y los datos solo pueden refutarlas (deck, Obs. 4.2). Cada una viene de las
definiciones de ClinicalTrials.gov o de un catálogo oficial; `staging.verificar_df` comprueba que la instancia no las
contradiga (0 pares que violan en las siete).

| | Dependencia | Origen |
| --- | --- | --- |
| σ1 | `nct_id → S − {nct_id}` | un registro por estudio |
| σ2 | `patrocinador → clase_patrocinador` | la clase (Funder Type) es de la organización |
| σ3 | `sede_pais sede_descripcion → sede_institucion sede_ciudad sede_entidad sede_cp` | los componentes de una sede salen de su texto |
| σ4 | `sede_entidad → ent_nombre ent_abreviatura ent_poblacion` | catálogo INEGI |
| σ5 | `ent_nombre → sede_entidad` | el nombre de la entidad también la identifica |
| σ6 | `nct_id med_tipo med_orden → med_descripcion` | posición de la medida en su lista |
| σ7 | `doc_url → nct_id doc_tipo doc_etiqueta` | cada archivo es de un estudio |

Las candidatas refutadas (ρ1–ρ9, README §4.3) explican decisiones del diseño: ρ3 obliga a tratar `(int_tipo,
int_nombre)` como unidad; ρ4 (Guadalupe en Jalisco y Nuevo León) obliga a identificar la ciudad por `(entidad,
nombre)`; ρ5–ρ7 impiden sacar la ciudad del código postal o de la institución.

### 2.2 Dependencias multivaluadas (Σ_M)

Las listas de un estudio son independientes entre sí, así que para `i = 1, …, 10`:

```
μi :  nct_id ↠ Li
```

Por el teorema de Fagin (deck, Teorema 9.6; AHV Def. 8.3.2, p. 170), `μi` vale si y solo si
`r = π_{nct_id ∪ Li}(r) ⋈ π_{U − Li}(r)`. Se comprobó con `EXCEPT` en un estudio (NCT04467840, 8 tuplas, 0 inventadas) y
de forma global para `μ1` (28,548 tuplas, 0 faltantes). Dos contraejemplos muestran dónde **no** hay independencia:
separar `int_tipo` de `int_nombre` inventa 2,893 tuplas y separar la ciudad de la institución inventa 45,671.

`U` no está en 4NF ni en BCNF. La clausura `nct_id⁺ = S ∪ {clase_patrocinador}` no contiene `condicion` ni ningún otro
atributo de las listas, así que `nct_id` no es superclave de `U`. Entonces `σ1` viola BCNF (deck, Def. 7.10; AHV Def.
11.2.1, p. 251) y `μ1` viola 4NF (deck, Def. 9.9; AHV Def. 11.2.2, p. 252).

## 3. Cortes de Heath: hasta BCNF

El algoritmo de descomposición en BCNF (deck, Algoritmo 8.1; AHV Algoritmo 11.2.7, p. 255) toma una parte `Ui` y una
dependencia `X → A` que la viola, y reemplaza `Ui` por `X⁺ ∩ Ui` y `(Ui − X⁺) ∪ X`. Cada corte es sin pérdida por el
teorema de Heath (deck, Teorema 6.4; AHV Prop. 8.2.2, p. 164).

| Corte | Violación | `X⁺ ∩ Ui` (sale) | Resto |
| --- | --- | --- | --- |
| H1 | σ4 en `U` | `E = {sede_entidad, ent_nombre, ent_abreviatura, ent_poblacion}` | `U − {ent_nombre, ent_abreviatura, ent_poblacion}` |
| H2 | σ3 en el resto | `SEDE = {sede_pais, sede_descripcion, sede_institucion, sede_ciudad, sede_entidad, sede_cp}` | sin institución, ciudad, entidad ni CP |
| H3 | σ2 | `ORG = {patrocinador, clase_patrocinador}` | sin `clase_patrocinador` |
| H4 | σ1 | `ESTUDIO = S` | `{nct_id} ∪ L1 ∪ … ∪ L7 ∪ L8 ∪ L9 ∪ {sede_pais, sede_descripcion}` |
| H5 | σ7 | `DOC = {doc_url, nct_id, doc_tipo, doc_etiqueta}` | sin `doc_tipo` ni `doc_etiqueta` |
| H6 | σ6 | `MED = {nct_id, med_tipo, med_orden, med_descripcion}` | sin `med_descripcion` |

Cada parte que sale está en BCNF: su lado izquierdo es su clave y no hereda otras dependencias no triviales. `E` tiene
dos claves, `sede_entidad` y `ent_nombre` (σ5). Lo que queda,

```
R = {nct_id, condicion, int_tipo, int_nombre, colaborador, fase, grupo_edad, rol_cegado, otro_id,
     med_tipo, med_orden, doc_url, sede_pais, sede_descripcion},
```

no tiene dependencias funcionales no triviales: su única clave es `R` completa y está en BCNF.

## 4. Cortes de Fagin: hasta 4NF

`R` está en BCNF pero no en 4NF: `nct_id ↠ condicion` es no trivial y `nct_id` no es superclave. El algoritmo de
descomposición en 4NF (deck, Algoritmo 9.11; Prop. 9.12) reemplaza la parte `Ui` por `X ∪ (Y ∩ Ui)` y `Ui − (Y − X)`;
cada corte es sin pérdida por el teorema de Fagin.

| Corte | Por | Sale | Observación |
| --- | --- | --- | --- |
| F1 | μ1 | `{nct_id, condicion}` | |
| F2 | μ2 | `{nct_id, int_tipo, int_nombre}` | el par no se separa (contraejemplo 4a) |
| F3 | μ3 | `{nct_id, colaborador}` | |
| F4 | μ4 | `{nct_id, fase}` | |
| F5 | μ5 | `{nct_id, grupo_edad}` | |
| F6 | μ6 | `{nct_id, rol_cegado}` | |
| F7 | μ7 | `{nct_id, otro_id}` | |
| F8 | μ8 | `{nct_id, med_tipo, med_orden}` | contenida en `MED`: se quita |
| F9 | μ9 | `{nct_id, doc_url}` | contenida en `DOC`: se quita |
| — | resto | `{nct_id, sede_pais, sede_descripcion}` | la sede completa (contraejemplo 4b) |

Quitar una parte contenida en otra no cambia la reunión: si `Uj ⊆ Ui`, entonces `π_Uj(r) = π_Uj(π_Ui(r))` (deck,
Lema 8.4), y reunir `π_Ui(r)` con una proyección suya no agrega ni quita tuplas. Es el mismo paso «quitar las partes
contenidas en otra» del algoritmo de síntesis (deck, Algoritmo 8.11).

Cada parte que sale tiene dos o tres atributos, todos en la clave. Con dos atributos toda DMV es trivial (deck,
Prop. 9.3: `Y ⊆ X` o `XY = U`). Con tres, las DMV que podrían valer, como `nct_id ↠ int_tipo`, quedan refutadas por
los contraejemplos. Todas las partes están en 4NF.

## 5. Refinamientos de diseño

Estos pasos no cambian la forma normal; mejoran el esquema físico.

1. **Llaves sustitutas.** `condicion_id`, `intervencion_id`, `organizacion_id`, `sede_id`, `pais_id` y `ciudad_id`
   (`GENERATED ALWAYS AS IDENTITY`) sustituyen a claves naturales largas. La clave natural queda como `UNIQUE`. Como la
   sustituta y la natural se determinan mutuamente, las dependencias y las formas normales se conservan.
2. **Una sola entidad para patrocinadores y colaboradores.** `patrocinador` y `colaborador` comparten dominio (las mismas
   organizaciones aparecen en ambos papeles), así que `ORG` y la parte F3 apuntan a `organizacion`.
   `clase_codigo` es `NULL` para las organizaciones que solo colaboran.
3. **Especialización de la sede (ISA).** La institución, la ciudad, la entidad y el CP solo se conocen para las sedes
   mexicanas. En lugar de una tabla `SEDE` llena de nulos, `sede(sede_id, pais_id, descripcion)` es la generalización y
   `sede_mexico(sede_id, ciudad_id, institucion, codigo_postal)` la especialización (relación 1 a 0..1, misma llave).
4. **Ciudad.** Con `ciudad_id ↔ (clave_entidad, nombre)`, la parte mexicana tendría `ciudad_id → clave_entidad,
   nombre_ciudad` con `ciudad_id` no superclave: un corte de Heath más produce `ciudad`. La entidad de una sede se
   obtiene por `ciudad`, nunca se copia (19,921 copias → 194).
5. **Catálogos de dominio.** Los códigos de ClinicalTrials.gov (estatus, tipo de estudio, clase de organización, fase,
   grupo de edad, tipo de intervención) son tablas con descripción en español: el dominio queda como dato y las llaves
   foráneas lo hacen cumplir.
6. **Integridad referencial.** Cada llave foránea es una dependencia de inclusión entre partes de la descomposición
   (AHV, Ejemplo 11.2.16, p. 259: `R2[T] ⊆ R1[T]`). Las tablas de lista usan `ON DELETE CASCADE` hacia `estudio`; las
   referencias a catálogos y entidades, no (borrar una fase usada es un error `23503`).

## 6. Verificación del esquema final

| Tabla | Clave primaria | Otras claves | Dependencias no triviales que hereda | Forma normal |
| --- | --- | --- | --- | --- |
| `estudio` | `nct_id` | — | σ1 | 4NF |
| `organizacion` | `organizacion_id` | `nombre` | σ2 (`nombre → clase`) | 4NF |
| `entidad_federativa` | `clave` | `nombre`, `abreviatura` | σ4, σ5 | 4NF |
| `ciudad` | `ciudad_id` | `(clave_entidad, nombre)` | solo las de sus claves | 4NF |
| `sede` | `sede_id` | `(pais_id, descripcion)` | solo las de sus claves | 4NF |
| `sede_mexico` | `sede_id` | — | `sede_id → ciudad_id institucion codigo_postal` (σ3) | 4NF |
| `medida_resultado` | `(nct_id, tipo, orden)` | — | σ6 | 4NF |
| `documento` | `url` | — | σ7 | 4NF |
| `condicion`, `intervencion`, `pais` | sustituta | nombre (o `(tipo, nombre)`) | solo las de sus claves | 4NF |
| 8 tablas de lista o puente | todos sus atributos | — | ninguna | 4NF |
| 6 catálogos | `codigo` | `descripcion` (y `orden` en `fase`) | solo las de sus claves | 4NF |

En todas, el lado izquierdo de cada dependencia funcional no trivial es superclave (BCNF) y no hay dependencias
multivaluadas no triviales cuyo lado izquierdo no sea superclave (4NF). Como 4NF implica BCNF (deck, Teorema 9.10), el
esquema también está en BCNF, 3NF y 2NF.

**Preservación de dependencias** (deck, Def. 6.9). σ1, σ2, σ4–σ7 caben cada una en una tabla y las hace cumplir una
`PRIMARY KEY` o un `UNIQUE`. σ3 se obtiene por transitividad de `UNIQUE (pais_id, descripcion)` en `sede`, la llave
de `sede_mexico` y la llave de `ciudad`, así que está en la clausura de la unión de las proyecciones. No se perdió
ninguna regla, cosa que 4NF no garantiza en general (deck, Prop. 8.5).

**Sin pérdida** (deck, Def. 6.2; AHV Teorema 11.2.3, p. 253). Los teoremas de Heath y Fagin lo garantizan para
cualquier instancia que cumpla Σ. Además se comprobó en la instancia: la contención `r ⊆ ⋈` siempre vale (deck,
Lema 6.3) y [`05_validacion_sin_perdida.sql`](../sql/04_normalizacion/05_validacion_sin_perdida.sql) muestra con
`EXCEPT` en ambos sentidos que la reconstrucción de cada uno de los 12 componentes desde las tablas en 4NF tiene
**0 tuplas inventadas y 0 perdidas** contra las tablas limpias de `staging`. Las listas vacías no son un problema:
un estudio sin colaboradores simplemente no tiene renglones en `estudio_colaborador`.

## 7. Diagrama entidad-relación (Mermaid)

Generado desde el catálogo por [`scripts/generar_er.py`](../scripts/generar_er.py). La versión con todas las columnas
está en [`er/diagrama_er.mmd`](er/diagrama_er.mmd) y en [PNG](er/diagrama_er.png).

```mermaid
erDiagram
    entidad_federativa ||--o{ ciudad : "clave_entidad"
    ciudad ||--o{ sede_mexico : "ciudad_id"
    sede ||--o| sede_mexico : "sede_id"
    pais ||--o{ sede : "pais_id"
    estudio ||--o{ estudio_sede : "nct_id"
    sede ||--o{ estudio_sede : "sede_id"
    organizacion ||--o{ estudio : "patrocinador_id"
    clase_organizacion |o--o{ organizacion : "clase_codigo"
    estatus_estudio ||--o{ estudio : "estatus_codigo"
    tipo_estudio ||--o{ estudio : "tipo_estudio_codigo"
    estudio ||--o{ estudio_colaborador : "nct_id"
    organizacion ||--o{ estudio_colaborador : "organizacion_id"
    estudio ||--o{ estudio_condicion : "nct_id"
    condicion ||--o{ estudio_condicion : "condicion_id"
    estudio ||--o{ estudio_intervencion : "nct_id"
    intervencion ||--o{ estudio_intervencion : "intervencion_id"
    tipo_intervencion ||--o{ intervencion : "tipo_codigo"
    estudio ||--o{ estudio_fase : "nct_id"
    fase ||--o{ estudio_fase : "fase_codigo"
    estudio ||--o{ estudio_grupo_edad : "nct_id"
    grupo_edad ||--o{ estudio_grupo_edad : "grupo_codigo"
    estudio ||--o{ estudio_rol_enmascarado : "nct_id"
    estudio ||--o{ identificador_secundario : "nct_id"
    estudio ||--o{ medida_resultado : "nct_id"
    estudio ||--o{ documento : "nct_id"
```
