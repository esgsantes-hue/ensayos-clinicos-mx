# Investigación clínica con sede en México: del CSV desnormalizado a un esquema en 4NF

Proyecto final · **COM-12101 Bases de Datos** · Departamento Académico de Computación · agosto–diciembre 2026

**Emiliano Santes Gómez** · Clave única: **000224081** · GitHub: [esgsantes-hue](https://github.com/esgsantes-hue)

**Presentación final:** [PDF de 20 diapositivas](docs/presentacion/presentacion.pdf) · [verla aquí en el README](#9-presentación-final)

> **En una frase.** Tomamos los 5,884 estudios clínicos con al menos una sede en México registrados en
> ClinicalTrials.gov (un CSV de 30 columnas, 69 MB, con listas metidas en las celdas), los cargamos a
> PostgreSQL 18, los limpiamos **solo con SQL**, los normalizamos hasta **cuarta forma normal** con cortes de
> Heath y de Fagin (25 tablas, unión sin pérdida verificada), analizamos los resultados con funciones de ventana y
> expusimos las 25 tablas en una **API REST con FastAPI**.

**Hallazgos principales** (detalle en la [sección 5](#5-análisis-de-resultados-etapa-4)):

1. **La industria pone dos de cada tres estudios** (65.6 %). Roche, Lilly y AstraZeneca encabezan la lista, pero el
   mercado **no está concentrado** (HHI = 162; los 4 primeros suman 17.1 %).
2. **México es una sede menor en los estudios de la industria**: el 89.8 % son multinacionales, con una mediana de
   15 países y 89 sedes, de las cuales solo 3 están en México. En cambio, el 86.9 % de los estudios académicos y de
   gobierno se hacen solo en México.
3. **La investigación está muy concentrada**: CDMX, Jalisco y Nuevo León participan en el 83.7 % de los estudios.
   Por población, la CDMX tiene 382 estudios por millón de habitantes y Chiapas 7.
4. **La transparencia tiene dos velocidades**: el 81 % de los estudios de la industria (fase 2 a 4, concluidos) publicó
   resultados en el registro, contra el 20 % de los no industriales. Además, la industria registra a tiempo el 89 % de
   sus estudios y el resto de los patrocinadores el 45 %.
5. **La COVID-19 fue un choque pasajero**: en 2020 fueron el 34 % de los estudios que iniciaron, y en 2023 el 1 %.

**Replicar todo en tres comandos** (PostgreSQL 18 en `localhost:5423`, usuario `postgres`, contraseña `password`, como el
entorno del curso):

```bash
bash scripts/reconstruir_todo.sh                      # carga, EDA, limpieza, 4NF, vistas, análisis (~1.5 min)
pip install -r api/requirements.txt && cd api && pytest   # 11 pruebas de la API
uvicorn app.main:app --port 8000                      # http://localhost:8000/docs
```

---

## Contenido

1. [Conjunto de datos (etapa 1)](#1-conjunto-de-datos-etapa-1)
2. [Estructura del repositorio](#2-estructura-del-repositorio)
3. [Limpieza y carga preliminar (etapa 2)](#3-limpieza-y-carga-preliminar-etapa-2)
4. [Normalización hasta 4NF (etapa 3)](#4-normalización-hasta-4nf-etapa-3)
5. [Análisis de resultados (etapa 4)](#5-análisis-de-resultados-etapa-4)
6. [Extras con los temas del curso](#6-extras-con-los-temas-del-curso)
7. [API REST con FastAPI (etapa 5)](#7-api-rest-con-fastapi-etapa-5)
8. [Replicación](#8-replicación)
9. [Presentación final](#9-presentación-final)
10. [Referencias](#10-referencias)

---

## 1. Conjunto de datos (etapa 1)

### Enlaces directos

| Recurso | Enlace |
| --- | --- |
| Búsqueda en el portal (estudios con sede en México) | <https://clinicaltrials.gov/search?locStr=Mexico&country=Mexico> |
| Consulta exacta que usamos (API v2, CSV) | <https://clinicaltrials.gov/api/v2/studies?query.locn=AREA%5BLocationCountry%5DMexico&format=csv&pageSize=1000> |
| Documentación de la API | <https://clinicaltrials.gov/data-api/api> |
| Definiciones oficiales de cada elemento | <https://clinicaltrials.gov/policy/protocol-definitions> |
| Copia exacta usada en el proyecto | [`data/raw/ctg_estudios_mexico.csv.gz`](data/raw/ctg_estudios_mexico.csv.gz) y sus [metadatos](data/raw/metadatos_descarga.json) |

La API devuelve páginas de 1,000 estudios y el encabezado `x-next-page-token` para pedir la siguiente;
[`scripts/descargar_datos.py`](scripts/descargar_datos.py) junta las 6 páginas en un solo CSV (biblioteca estándar de
Python, sin dependencias). **Corte de datos de ClinicalTrials.gov: 2026-12-01 10:00** (API 2.0.5); SHA-256 del CSV:
`d12e9705460be913c589762cedfc1d1f941663b1044910571d3e47e7e1a7e980`.

### Descripción del conjunto de datos

**Resumen.** Cada renglón es un estudio clínico (ensayo intervencional, estudio observacional o programa de acceso
ampliado) registrado en ClinicalTrials.gov con al menos una sede en México. El registro describe el estudio:
título y resumen, enfermedades estudiadas, intervenciones (fármacos, dispositivos, procedimientos…), diseño
(aleatorización, cegamiento, fases), patrocinador y colaboradores, participantes, fechas clave, medidas de
resultado, documentos publicados y **todas sus sedes en el mundo**, no solo las mexicanas.

**Origen y autoría.** ClinicalTrials.gov lo opera la Biblioteca Nacional de Medicina (NLM) de los Institutos
Nacionales de Salud (NIH) de EE. UU. La información **no la recolecta la NLM**: la capturan los patrocinadores o
investigadores responsables de cada estudio en el sistema PRS, y la NLM la revisa y publica.

**Justificación.** El registro nació de la ley FDAMA de 1997 (sección 113), que obligó a crear un recurso público
sobre ensayos de fármacos para enfermedades graves; se abrió en el año 2000. Lo ampliaron la política del ICMJE de 2005
(las revistas médicas solo publican ensayos registrados antes de reclutar), la ley FDAAA 801 de 2007 (más estudios
obligados y una base de resultados desde 2008) y la regla final 42 CFR Part 11, vigente desde enero de 2017. El
problema de fondo es la **transparencia**: evitar que los estudios con resultados desfavorables desaparezcan sin
publicarse y ayudar a los pacientes a encontrar estudios en los que puedan participar.

**Disponibilidad y acceso.** Portal web y API REST pública (sin registro ni llave) en <https://clinicaltrials.gov>.
El uso de los datos está sujeto a los [términos y condiciones](https://clinicaltrials.gov/about-site/terms-conditions):
citar a ClinicalTrials.gov como fuente, indicar la fecha de procesamiento de los datos y describir las modificaciones
hechas. Este README cumple los tres: fuente y corte arriba, y modificaciones en la sección 3.

**Periodicidad de actualización.** Diaria: cada día se publican estudios nuevos y cambios a los existentes (estados,
fechas, sedes, resultados). Un registro nunca se borra; su historial de versiones queda disponible. Por eso fijamos un
corte y versionamos la copia comprimida del CSV.

**Dimensiones.** **5,884 renglones × 30 columnas** (68,969,019 bytes). Como varias celdas son listas, el contenido
real es mucho mayor: 537,735 sedes, 64,111 medidas de resultado, 13,697 intervenciones, 10,275 identificadores
secundarios y 9,376 condiciones. El esquema normalizado tiene 25 tablas y 999,428 renglones.

**Diccionario de datos.** Definiciones basadas en las [definiciones oficiales](https://clinicaltrials.gov/policy/protocol-definitions)
de ClinicalTrials.gov. «Lista» indica una celda con varios valores separados por `|` (o por `, ` en `Age`). La columna
*% nulos* viene de [`eda_07_valores_nulos`](docs/resultados/eda_07_valores_nulos.txt). El diccionario del esquema
normalizado está en [`docs/diccionario_datos.md`](docs/diccionario_datos.md).

| # | Columna | Tipo | Clase | Significado | Ejemplo | % nulos |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `NCT Number` | texto `NCT` + 8 dígitos | Identificador | Clave única que asigna ClinicalTrials.gov al registrar el estudio | NCT04467840 | 0 |
| 2 | `Study Title` | texto | Texto libre | Título breve del estudio en lenguaje sencillo | Opaganib… in COVID-19 Pneumonia | 0 |
| 3 | `Study URL` | texto (URL) | Identificador | Página del registro; se deriva del NCT | https://clinicaltrials.gov/study/NCT04467840 | 0 |
| 4 | `Acronym` | texto | Texto libre | Sigla del estudio, si la tiene | TRANEXAMICO | 61.6 |
| 5 | `Study Status` | categoría (14) | Cualitativa | Estado general de reclutamiento (Overall Status) | COMPLETED | 0 |
| 6 | `Brief Summary` | texto | Texto libre | Resumen breve del propósito del estudio | A phase 2/3 multi-center… | 0 |
| 7 | `Study Results` | `YES`/`NO` | Cualitativa | ¿Tiene resultados publicados en el registro? | YES | 0 |
| 8 | `Conditions` | lista | Cualitativa | Enfermedades o condiciones estudiadas | COVID-19\|Lung Infection | 0 |
| 9 | `Interventions` | lista `TIPO: nombre` | Cualitativa | Intervenciones evaluadas y su tipo | DRUG: Opaganib\|DRUG: Placebo | 4.6 |
| 10 | `Primary Outcome Measures` | lista | Texto libre | Medidas de resultado primarias: «medida, descripción, plazo» | Supplemental Oxygen Requirement, …, 14 days | 0.9 |
| 11 | `Secondary Outcome Measures` | lista | Texto libre | Medidas de resultado secundarias | — | 13.4 |
| 12 | `Other Outcome Measures` | lista | Texto libre | Otras medidas de resultado | — | 92.3 |
| 13 | `Sponsor` | texto | Cualitativa | Organización (o persona) patrocinadora responsable | RedHill Biopharma Limited | 0 |
| 14 | `Collaborators` | lista | Cualitativa | Organizaciones colaboradoras | — | 76.4 |
| 15 | `Sex` | `ALL`/`FEMALE`/`MALE` | Cualitativa | Sexo de los participantes elegibles | ALL | 0 |
| 16 | `Age` | lista (`, `) | Cualitativa | Grupos de edad elegibles: CHILD (<18), ADULT (18–64), OLDER_ADULT (65+) | ADULT, OLDER_ADULT | 0 |
| 17 | `Phases` | lista | Cualitativa (ordinal) | Fase clínica: EARLY_PHASE1, PHASE1 … PHASE4, NA (no aplica) | PHASE2\|PHASE3 | 11.1 |
| 18 | `Enrollment` | entero | **Cuantitativa** | Participantes inscritos (reales o estimados) | 475 | 0.5 |
| 19 | `Funder Type` | categoría (7) | Cualitativa | Clase del patrocinador: INDUSTRY, OTHER, OTHER_GOV, NIH, FED, NETWORK, INDIV | INDUSTRY | 0 |
| 20 | `Study Type` | categoría (3) | Cualitativa | INTERVENTIONAL, OBSERVATIONAL o EXPANDED_ACCESS | INTERVENTIONAL | 0 |
| 21 | `Study Design` | texto compuesto | Cualitativa | Asignación, modelo, cegamiento (y quién está cegado) y propósito; en observacionales, modelo y perspectiva temporal | Allocation: RANDOMIZED \| Intervention Model: PARALLEL \| Masking: QUADRUPLE (…) \| Primary Purpose: TREATMENT | 0.3 |
| 22 | `Other IDs` | lista | Texto libre | Otros identificadores: protocolo del patrocinador, EudraCT, etc. | ABC-201 | 0 |
| 23 | `Start Date` | fecha `AAAA-MM[-DD]` | **Temporal** | Inicio del reclutamiento (real o estimado) | 2020-08-21 | 0.4 |
| 24 | `Primary Completion Date` | fecha | **Temporal** | Última recolección de datos del desenlace primario | 2021-07-18 | 2.2 |
| 25 | `Completion Date` | fecha | **Temporal** | Fin del estudio | 2021-07-18 | 1.7 |
| 26 | `First Posted` | fecha | **Temporal** | Primera publicación del registro en el portal | 2020-07-13 | 0 |
| 27 | `Results First Posted` | fecha | **Temporal** | Primera publicación de resultados | 2023-10-19 | 60.3 |
| 28 | `Last Update Posted` | fecha | **Temporal** | Última actualización publicada | 2025-07-31 | 0 |
| 29 | `Locations` | lista | Texto semiestructurado | Sedes: «institución, ciudad, estado, CP, país» | ABC-201 Site 501, Mexico City, Mexico | 0 |
| 30 | `Study Documents` | lista | Texto libre | Documentos publicados: «tipo, URL» | Study Protocol, https://cdn.clinicaltrials.gov/… | 77.8 |

**Variables cuantitativas.** Solo `Enrollment` es numérica en el original. En el análisis derivamos otras: número de
sedes, países, condiciones e intervenciones por estudio; duración en meses; días entre el inicio y el registro, y
entre el fin primario y la publicación de resultados; estudios por millón de habitantes por entidad.

**Variables cualitativas.** `Study Status`, `Study Results`, `Sex`, `Age`, `Phases`, `Funder Type`, `Study Type`, los
seis componentes de `Study Design` y, como etiquetas de alta cardinalidad, `Conditions`, `Interventions`, `Sponsor`
y `Collaborators`.

**Texto no estructurado.** `Study Title`, `Brief Summary`, `Acronym`, las tres columnas de medidas de resultado,
`Other IDs` y `Study Documents`. `Locations` es semiestructurado: tiene un orden de componentes, pero cada sede lo
cumple a su manera (la sección 3.4 explica cómo lo resolvimos).

**Series temporales.** Las seis fechas (23 a 28). Las tres primeras pueden traer solo año y mes (6,312 valores) y ser
estimadas (fechas futuras); las tres de publicación siempre traen el día.

**Visión estratégica.** El objetivo es **caracterizar la investigación clínica que se hace en México y el papel del
país en ella**: cuánta hay y cómo ha cambiado, quién la financia, qué enfermedades estudia, en qué entidades e
instituciones se concentra, si México es protagonista o una sede menor en los estudios multinacionales, cómo se diseñan
y terminan los estudios y qué tan transparentes son (registro oportuno y publicación de resultados). Se implementa en
cinco capas reproducibles: staging del CSV crudo → limpieza solo con SQL → esquema en 4NF → vistas con atributos
enriquecidos → consultas analíticas con funciones de ventana, más una API para consultar y modificar el esquema.

**Consideraciones éticas.**

* *Datos personales.* El registro no contiene datos de pacientes: solo describe estudios. Sí aparecen nombres de
  personas cuando un investigador se registra como patrocinador o colaborador (p. ej., investigadores independientes),
  y nombres de instituciones. Los tratamos como datos públicos de quien registra y no los usamos para perfilar personas.
* *Sesgo de cobertura.* ClinicalTrials.gov es un registro de EE. UU.: los estudios mexicanos registrados solo en otros
  registros no aparecen, y la cobertura favorece a los estudios de la industria y multinacionales, que tienen obligación
  o incentivo de registrarse aquí. Los resultados describen a **los estudios registrados**, no a toda la investigación
  clínica del país.
* *Calidad autodeclarada.* Los datos los captura cada patrocinador y no se auditan. Encontramos estudios
  «reclutando» con fecha de fin vencida, fechas estimadas y hasta un estudio de Albuquerque, Nuevo México, que el propio
  registro cuenta como sede en México (sección 3.3).
* *Sedes anonimizadas.* La industria anonimiza el 56 % de sus participaciones de sede en México («Research Site»): por eso
  subestimamos la participación de instituciones concretas y no se debe usar este análisis para evaluar a una
  institución.
* *Clasificaciones aproximadas.* Las áreas terapéuticas se asignan con reglas sobre el nombre de la condición y la
  ubicación de cada sede con reglas y catálogos (INEGI, SEPOMEX). Son aproximaciones documentadas, no diagnósticos.
* *Uso responsable.* Comparar entidades «por millón de habitantes» no es un juicio sobre su sistema de salud, y los
  indicadores de transparencia no implican incumplimiento legal: no todos los estudios están obligados a publicar en
  este registro.

---

## 2. Estructura del repositorio

```
├── data/raw/                     ctg_estudios_mexico.csv.gz (copia exacta) y metadatos_descarga.json
├── scripts/
│   ├── descargar_datos.py        descarga desde la API v2 (biblioteca estándar)
│   ├── reconstruir_todo.sh       corre todo el SQL en orden y guarda los resultados
│   ├── generar_figuras.py        figuras y tablas del README a partir de sql/06_analisis
│   └── generar_er.py             diagrama E-R y diccionario de datos leídos del catálogo de PostgreSQL
├── sql/
│   ├── 00_configuracion/         base de datos, esquemas y extensiones
│   ├── 01_staging/               tabla cruda, \copy y funciones de apoyo
│   ├── 02_eda/                   las 8 preguntas del análisis exploratorio
│   ├── 03_limpieza/              catálogos de referencia, estudio limpio, listas y sedes
│   ├── 04_normalizacion/         DF, DMV, DDL en 4NF, carga y validación sin pérdida
│   ├── 05_extras/                índices medidos, vistas/vista materializada y auditoría
│   └── 06_analisis/              11 consultas analíticas (A1–A11)
├── api/                          FastAPI: app/ (CRUD de las 25 tablas) y tests/
├── docs/
│   ├── resultados/               salida de cada script SQL (texto plano)
│   ├── figuras/                  fig01–fig08
│   ├── er/                       diagrama E-R (PNG, SVG, DOT y Mermaid)
│   ├── presentacion/             diapositivas de la presentación final (PDF y PNG)
│   ├── normalizacion.md          derivación completa hasta 4NF
│   └── diccionario_datos.md      diccionario del esquema normalizado
└── docker-compose.yml            PostgreSQL 18 en el puerto 5423 (+ la API, opcional)
```

Los esquemas de la base `ensayos_mx` separan las capas: `staging` (crudo y limpieza), `ensayos` (4NF), `analisis`
(vistas) y `auditoria` (bitácora).

---

## 3. Limpieza y carga preliminar (etapa 2)

### 3.1 Scripts de carga y limpieza

Todos se ejecutan en orden con [`scripts/reconstruir_todo.sh`](scripts/reconstruir_todo.sh), que guarda la salida
de cada uno en [`docs/resultados/`](docs/resultados/).

| Script | Qué hace |
| --- | --- |
| [`00_configuracion/00_crear_base.sql`](sql/00_configuracion/00_crear_base.sql) | Borra (con `FORCE`) y crea la base `ensayos_mx`. |
| [`00_configuracion/01_esquemas.sql`](sql/00_configuracion/01_esquemas.sql) | Extensiones `unaccent` y `fuzzystrmatch` (Levenshtein) y los esquemas `staging`, `ensayos`, `analisis`, `auditoria`. |
| [`01_staging/01_crear_tabla_cruda.sql`](sql/01_staging/01_crear_tabla_cruda.sql) | `staging.ctg_crudo`: 30 columnas `text`, una por columna del CSV, más un `fila_id` de identidad. Todo entra como texto para que ningún valor sucio rompa la carga. |
| [`01_staging/02_cargar_csv.sql`](sql/01_staging/02_cargar_csv.sql) | `\copy … FROM 'data/raw/ctg_estudios_mexico.csv' (FORMAT csv, HEADER, ENCODING 'UTF8')` y conteo de verificación. |
| [`01_staging/03_funciones_apoyo.sql`](sql/01_staging/03_funciones_apoyo.sql) | Funciones SQL y PL/pgSQL: reparar mojibake, normalizar texto, claves de comparación, convertir fechas `AAAA-MM`, partir listas conservando el orden y `perfil_columnas` (SQL dinámico que perfila cualquier tabla). |
| [`02_eda/01…08`](sql/02_eda/) | Una consulta por cada pregunta del análisis exploratorio (sección 3.3). |
| [`03_limpieza/01_catalogos_referencia.sql`](sql/03_limpieza/01_catalogos_referencia.sql) | Catálogos para estandarizar la geografía: 154 países, las 32 entidades con clave INEGI y población del Censo 2020 (suma verificada: 126,014,024), prefijos de código postal de SEPOMEX por entidad, ~270 ciudades, alcaldías y alias, y 15 reglas con expresiones regulares para las variantes de CDMX, Estado de México, etc. |
| [`03_limpieza/02_estudio_limpio.sql`](sql/03_limpieza/02_estudio_limpio.sql) | `staging.estudio_limpio`: un renglón por estudio con tipos correctos; `Study Design` partido en 6 atributos; fechas `AAAA-MM` al día 1; `Enrollment` 999999 → `NULL`; descarta `Study URL` y `Study Results` (redundantes). |
| [`03_limpieza/03_listas_limpias.sql`](sql/03_limpieza/03_listas_limpias.sql) | Parte cada lista en renglones (`l_condicion`, `l_intervencion`, `l_colaborador`, `l_fase`, `l_grupo_edad`, `l_rol_enmascarado`, `l_otro_id`, `l_medida`, `l_documento`), quita repetidos y unifica grafías. |
| [`03_limpieza/04_sedes.sql`](sql/03_limpieza/04_sedes.sql) | Parte `Locations`, identifica el país de cada sede y descompone cada sede mexicana en institución, ciudad, entidad y código postal (sección 3.4). |
| [`03_limpieza/05_resumen_limpieza.sql`](sql/03_limpieza/05_resumen_limpieza.sql) | Tablero de control: renglones por tabla, grafías unificadas y método con el que se resolvió cada entidad. |

### 3.2 Pasos de la carga

1. **Obtener el CSV.** `python scripts/descargar_datos.py` (o usar la copia comprimida; el script de reconstrucción la
   descomprime sola). La descarga escribe el encabezado una sola vez, porque las páginas siguientes de la API no lo
   traen, y sube el límite de tamaño de campo de `csv` porque algunas celdas de `Locations` pasan de 1 MB.
2. **Crear la base y los esquemas** (`00_configuracion`).
3. **Crear la tabla cruda** con 30 columnas de texto (`01_crear_tabla_cruda.sql`).
4. **Cargar** con `\copy` desde el cliente (`02_cargar_csv.sql`): 5,884 renglones, 5,884 NCT distintos, 30 columnas.
5. **Instalar las funciones de apoyo** y correr el EDA sobre el crudo.
6. **Limpiar** hacia tablas `staging.*` tipadas (`03_limpieza`), sin tocar nunca `ctg_crudo`.
7. **Normalizar y cargar** el esquema `ensayos` con `INSERT … SELECT` en una sola transacción (sección 4).

### 3.3 Resultados del análisis exploratorio

Cada inciso tiene su script en [`sql/02_eda/`](sql/02_eda/) y su salida completa en `docs/resultados/eda_*.txt`.

**Atributos con valores únicos** ([salida](docs/resultados/eda_01_valores_unicos.txt)). Solo `NCT Number` y `Study URL`
son únicos en los 5,884 renglones. `Other IDs` (5,878 distintos) y `Study Title` (5,864) casi lo son, pero no:
hay títulos repetidos y protocolos con identificadores genéricos como «1» o «01». Esto descarta al título como llave
(ρ1 en la sección 4).

**Rango de fechas** ([salida](docs/resultados/eda_02_rango_fechas.txt)).

| Columna | Mínima | Máxima | Solo año-mes | Nulos | En el futuro |
| --- | --- | --- | --- | --- | --- |
| `Start Date` | 1977-01-01 | 2028-01-01 | 2,024 | 23 | 12 |
| `Primary Completion Date` | 1999-09-01 | 2074-04-30 | 2,111 | 131 | 678 |
| `Completion Date` | 1999-09-01 | 2075-04-30 | 2,177 | 102 | 919 |
| `First Posted` | 2001-08-31 | 2026-12-01 | 0 | 0 | 0 |
| `Results First Posted` | 2009-03-16 | 2026-11-24 | 0 | 3,546 | 0 |
| `Last Update Posted` | 2005-06-24 | 2026-12-01 | 0 | 0 | 0 |

El estudio más antiguo (NCT03654222) inició en 1977 y se registró décadas después; las fechas futuras son estimadas
(estudios por iniciar o en curso). Por década de inicio: 1,255 en los 2000, 2,469 en los 2010 y 2,125 desde 2020.

**Estadísticas numéricas** ([salida](docs/resultados/eda_03_estadisticas_numericas.txt)).

| `Enrollment` | n | Mín. | Máx. | Promedio | Mediana | P75 |
| --- | --- | --- | --- | --- | --- | --- |
| Intervencionales | 5,216 | 0 | 63,227 | 937.5 | 263 | 709 |
| Observacionales | 638 | 0 | 999,999 | 4,549.2 | 249.5 | 1,256 |
| Todos | 5,854 | 0 | 999,999 | 1,331.1 | 261 | 738 |

El máximo 999,999 es un **valor centinela** («no sé cuántos»), no un estudio con un millón de pacientes; se limpia a
`NULL`. Por estudio, las listas tienen: 1.59 condiciones (máx. 46), 2.33 intervenciones (máx. 30), 0.39 colaboradores
(máx. 21), 11.5 países (máx. 109) y 91.4 sedes (mediana 36, máx. 1,745).

**Duplicados categóricos** ([salida](docs/resultados/eda_04_duplicados_categoricos.txt)). No hay NCT repetidos. Los
duplicados están en las grafías y dentro de las listas:

* 4,051 grafías de condiciones y 1,829 de organizaciones que, solo con minúsculas, sin acentos y sin puntuación, bajan a
  3,929 y 1,821. Ejemplos: «Diabetes Mellitus, Type 2» con 3 grafías (233 apariciones), «COVID-19» con 5,
  «Non-Small Cell Lung Cancer» con 4, «Universidad Autónoma de Querétaro» con y sin acentos.
* Elementos repetidos dentro de una misma celda: 636 intervenciones en 309 estudios, 224 sedes en 72 y 87
  identificadores en 71.

**Columnas redundantes** ([salida](docs/resultados/eda_05_columnas_redundantes.txt)).

* `Study URL` se reconstruye del NCT en 5,884 de 5,884 casos → se elimina.
* `Study Results = YES` si y solo si hay `Results First Posted` (0 pares que lo contradicen) → se elimina.
* `Funder Type` depende del patrocinador: 5,884 copias de solo 992 hechos distintos (4,892 copias redundantes) → va a
  la tabla `organizacion` (corte de Heath).
* El nivel de cegamiento (`DOUBLE`, `TRIPLE`…) debería coincidir con el número de roles cegados; 142 estudios no lo
  cumplen, así que no se puede derivar uno del otro y se guardan ambos.

**Distribución categórica** ([salida](docs/resultados/eda_06_distribucion_categorica.txt)).

| Atributo | Distribución |
| --- | --- |
| Tipo de estudio | Intervencional 88.9 % · Observacional 10.8 % · Acceso ampliado 0.3 % |
| Estado | Completado 61.5 % · Desconocido 9.4 % · Terminado 8.8 % · Reclutando 8.3 % · Activo sin reclutar 7.9 % · otros 4.1 % |
| Clase de patrocinador | Industria 65.6 % · Otro (universidades, hospitales) 25.3 % · Otro gobierno 7.9 % · Red 0.7 % · NIH 0.5 % |
| Fase (por elemento) | Fase 3 49.9 % · Fase 2 19.7 % · No aplica 18.0 % · Fase 4 7.6 % · Fase 1 4.4 % · Fase 1 temprana 0.3 % |
| Sexo | Todos 89.7 % · Mujeres 7.3 % · Hombres 3.0 % |
| Asignación | Aleatorizado 72.4 % · No aplica 10.0 % · No aleatorizado 6.1 % · (nulo) 11.6 % |
| Tipo de intervención | Fármaco 73.3 % · Otro 7.2 % · Biológico 6.8 % · Procedimiento 3.0 % · Dispositivo 2.9 % |

Los estudios con sede en México comparten sedes sobre todo con EE. UU. (en el 52 % de los estudios), España, Alemania,
Canadá, Polonia y Argentina.

**Valores nulos** ([salida](docs/resultados/eda_07_valores_nulos.txt)). Ver la última columna del diccionario. Los
nulos tienen sentido: `Other Outcome Measures` (92.3 %), `Study Documents` (77.8 %), `Collaborators` (76.4 %) y
`Acronym` (61.6 %) son opcionales; `Results First Posted` es nulo cuando no hay resultados; los 655 estudios sin
fase son los 638 observacionales, los 15 de acceso ampliado y solo 2 intervencionales.

**Inconsistencias** ([salida](docs/resultados/eda_08_inconsistencias.txt)).

| Regla | Casos |
| --- | --- |
| Fin antes del inicio · fin primario después del fin · resultados antes del registro | 0 · 0 · 0 |
| `RECRUITING`/`NOT_YET_RECRUITING` con fecha de fin ya vencida | 68 |
| `NOT_YET_RECRUITING` con inicio en el pasado | 50 |
| `WITHDRAWN` (retirado antes de reclutar) con participantes > 0 | 1 |
| Cegamiento con nivel pero sin roles cegados | 142 |
| Texto con mojibake (`Ã`, `Â`: UTF-8 leído como Latin-1) | 57 |
| Misma intervención con dos tipos en un estudio («Ranibizumab» como fármaco y como «otro») | 6 |
| Grafías distintas de «Ciudad de México» / «Estado de México» en las sedes | 107+ (`Mexico City`, `D.F.`, `Distrito Fededral`, `Mex Ctity`, `CDMX 06700`…) |
| Códigos postales con 3, 4 o 6 dígitos | 6 · 276 · 25 |
| Estudio cuya única sede «en México» es Albuquerque, Nuevo México (EE. UU.) | 1 (NCT02056015) |

### 3.4 Decisiones de limpieza (solo SQL)

* **Tipos y dominios.** Fechas `AAAA-MM` → día 1 (convención documentada en el DDL); `Enrollment` a entero y el
  centinela a `NULL`; `Study Design` partido en asignación, modelo de intervención, cegamiento, propósito, modelo
  observacional y perspectiva temporal, más la lista de roles cegados entre paréntesis.
* **Codificación.** `fn_reparar_mojibake` reconvierte el texto doblemente codificado (`convert_to(…, 'LATIN1')` →
  UTF-8) solo cuando el resultado es válido; deja 0 resúmenes con mojibake.
* **Grafías canónicas.** Para condiciones, intervenciones y organizaciones se calcula una *clave de comparación*
  (minúsculas, sin acentos, sin puntuación). En las condiciones la clave además ignora el orden de las palabras y une
  prefijos («non small» = «non-small»), así que «Colitis, Ulcerative» = «Ulcerative Colitis». Cada grupo toma como
  nombre canónico su grafía más frecuente. Resultado: condiciones 4,051 → 3,730 (321 unificadas), intervenciones
  7,507 → 6,965 (542) y organizaciones 1,829 → 1,819 (10). La clase de cada organización es la moda de sus
  apariciones; ninguna quedó ambigua.
* **Sedes.** Una sede es «institución, ciudad, estado, CP, país», pero muchas instituciones traen un `|` dentro del
  nombre, que es el separador de la lista. Se reunieron 485 fragmentos (un elemento que empieza con espacio continúa
  al anterior). Tres sedes de «New Mexico» o Tennessee marcadas como México se reasignaron a EE. UU., y 19 se quedaron
  sin país reconocible. Quedan 537,030 participaciones de sedes, 19,921 de ellas en México.
* **Geografía mexicana.** Cada sede mexicana se parte en componentes y cada componente se clasifica como genérico
  («Research Site»), lugar, institución o texto. Los lugares se reconocen en este orden de prioridad: reglas con
  expresiones regulares (115 grafías de CDMX), coincidencia exacta con el catálogo de alias, coincidencia parcial y,
  al final, Levenshtein ≤ 1 (≤ 2 en alias largos), para errores como «Distrito Fededral» o «Mexicalli». El código
  postal se normaliza (4 dígitos → se completa con el cero que coincide con la entidad del texto) y se valida contra los
  prefijos de SEPOMEX. Si la ciudad y el estado del texto no concuerdan, decide el código postal; si no hay código
  postal, decide la ciudad. Cuando el texto dice CDMX y el CP es del Estado de México (zona metropolitana), gana el CP
  (36 sedes); en los otros 128 conflictos gana el texto.
* **Resultado geográfico.** 11,468 sedes mexicanas distintas: entidad resuelta por texto en el 95.7 %, por código
  postal en el 2.9 % y sin dato en el 1.4 % (158 sedes con texto puramente genérico). Es decir, **98.6 % con
  entidad**. Las 32 entidades más la clave `00` («no especificada»), y 194 ciudades.

---

## 4. Normalización hasta 4NF (etapa 3)

La teoría sigue el deck del curso *Normalización* (numeración de definiciones y teoremas) y el libro de Abiteboul, Hull
y Vianu, *Foundations of Databases* (1995). La derivación completa, con las clausuras y la verificación de cada tabla,
está en [`docs/normalizacion.md`](docs/normalizacion.md).

### 4.1 Entidades identificadas

La descomposición intuitiva da más de las 5 entidades que pide el proyecto:

| Entidad | Tabla | Identificada por |
| --- | --- | --- |
| Estudio | `estudio` | `nct_id` |
| Organización (patrocinador o colaborador) | `organizacion` | `organizacion_id`; `nombre` único |
| Condición | `condicion` | `condicion_id`; `nombre` único |
| Intervención | `intervencion` | `intervencion_id`; (`tipo_codigo`, `nombre`) único |
| Sede (cualquier país) y su especialización mexicana | `sede`, `sede_mexico` | `sede_id`; (`pais_id`, `descripcion`) único |
| País · entidad federativa · ciudad | `pais`, `entidad_federativa`, `ciudad` | `pais_id` · clave INEGI · `ciudad_id`; (`clave_entidad`, `nombre`) único |
| Medida de resultado · documento | `medida_resultado`, `documento` | (`nct_id`, `tipo`, `orden`) · `url` |
| Catálogos de dominio | `estatus_estudio`, `tipo_estudio`, `clase_organizacion`, `fase`, `grupo_edad`, `tipo_intervencion` | `codigo` |

### 4.2 Diagrama entidad-relación

Generado por [`scripts/generar_er.py`](scripts/generar_er.py) **desde el catálogo de PostgreSQL**, así que coincide con el
DDL. Vista general (una caja por tabla con su llave primaria; azul: estudio y organizaciones, naranja: listas del
estudio, verde: sedes y geografía, gris: catálogos):

<p align="center"><img src="docs/er/diagrama_er_compacto.png" alt="Vista general del esquema en 4NF" width="900"></p>

<details>
<summary>Diagrama completo, con todas las columnas, tipos y llaves</summary>

<p align="center"><img src="docs/er/diagrama_er.png" alt="Diagrama E-R completo del esquema en 4NF" width="760"></p>

También en [SVG](docs/er/diagrama_er.svg) y en [Mermaid](docs/er/diagrama_er.mmd).
</details>

### 4.3 Dependencias funcionales no triviales (Σ)

Una dependencia funcional `X → Y` vale en `r` si dos tuplas iguales en `X` son iguales en `Y` (deck, Def. 4.1;
Abiteboul et al., Def. 8.2.1, p. 163). **Las dependencias se deciden con el negocio; los datos solo pueden refutarlas**
(deck, Obs. 4.2). Por eso cada dependencia de Σ viene de una regla de ClinicalTrials.gov o de un catálogo oficial, y en
SQL solo comprobamos que la instancia no la contradiga. La función PL/pgSQL `staging.verificar_df` cuenta los pares de
tuplas que violan `X → Y` (equivale a la autorreunión del curso `a.X = b.X AND a.Y <> b.Y`).
Script: [`01_dependencias_funcionales.sql`](sql/04_normalizacion/01_dependencias_funcionales.sql).

| | Dependencia | Regla de negocio | Valores de X | Pares que violan |
| --- | --- | --- | --- | --- |
| σ1 | `nct_id →` título, acrónimo, resumen, estatus, tipo, patrocinador, sexo, participantes, diseño (6 atributos), 6 fechas | Un registro por estudio | 5,884 | **0** |
| σ2 | `patrocinador → clase_patrocinador` | La clase es de la organización | 990 | **0** |
| σ3 | `(país, descripción de la sede) →` institución, ciudad, entidad, CP | Una sede es un texto; sus componentes salen de él | 11,468 | **0** |
| σ4 | `clave_entidad →` nombre, abreviatura, población 2020 | Catálogo INEGI | 32 | **0** |
| σ5 | `nombre_entidad → clave_entidad` | El nombre también es clave | 32 | **0** |
| σ6 | `(nct_id, tipo_medida, orden) → descripción` | Posición de la medida en su lista | 64,111 | **0** |
| σ7 | `url_documento →` nct_id, tipo, etiqueta | Cada archivo pertenece a un estudio | 2,422 | **0** |

**Dependencias candidatas que los datos refutan** (y por eso no están en Σ):

| | Dependencia | Pares que violan | Contraejemplo |
| --- | --- | --- | --- |
| ρ1 | `título → nct_id` | 20 | Títulos repetidos entre estudios distintos |
| ρ2 | `acrónimo → nct_id` | 97 | Acrónimos como «COVID» se repiten |
| ρ3 | `(nct_id, nombre_intervención) → tipo` | 5 | NCT00879970: «Placebo» como `DIETARY_SUPPLEMENT` y como `DRUG` |
| ρ4 | `ciudad → entidad` | 1 | Guadalupe está en Jalisco y en Nuevo León → la ciudad se identifica por (entidad, nombre) |
| ρ5 | `código_postal → ciudad` | 317 | Un mismo CP aparece con dos ciudades (municipios conurbados) |
| ρ6 | `código_postal → entidad` | 76 | Errores de captura en los CP |
| ρ7 | `institución → ciudad` | 6,444 | «Research Site» y cadenas de hospitales en varias ciudades |
| ρ8 | `nombre_estado → país` | 4 | «Distrito Federal» es estado de México y de Brasil |
| ρ9 | `(nct_id, tipo, descripción) → orden` | 1 | Una medida repetida en dos posiciones |

### 4.4 Dependencias multivaluadas no triviales

`X ↠ Y` vale si, para cada par de tuplas iguales en `X`, existe la tupla que toma `Y` de la primera y el resto de la
segunda (deck, Def. 9.1; Abiteboul et al., Def. 8.3.2, p. 170). Por el **teorema de Fagin** (deck, Teorema 9.6),
`X ↠ Y` vale si y solo si `r = π_XY(r) ⋈ π_XW(r)`, con `W = U − XY`. Script:
[`02_dependencias_multivaluadas.sql`](sql/04_normalizacion/02_dependencias_multivaluadas.sql).

**Regla de negocio:** las 10 listas de un estudio son **independientes entre sí**. El registro no asocia una condición
con una sede ni una fase con una medida. Por lo tanto, para cada lista `L`:

| | Dependencia multivaluada | Atributos de la lista |
| --- | --- | --- |
| μ1 | `nct_id ↠ condicion` | nombre de la condición |
| μ2 | `nct_id ↠ (tipo_intervencion, nombre_intervencion)` | el **par** es la unidad (ρ3 y contraejemplo 4a) |
| μ3 | `nct_id ↠ colaborador` | organización colaboradora |
| μ4 | `nct_id ↠ fase` | fase |
| μ5 | `nct_id ↠ grupo_edad` | grupo de edad |
| μ6 | `nct_id ↠ rol_enmascarado` | quién está cegado |
| μ7 | `nct_id ↠ identificador_secundario` | otro identificador |
| μ8 | `nct_id ↠ (tipo_medida, orden, descripcion)` | medida de resultado |
| μ9 | `nct_id ↠ (url, tipo_documento, etiqueta)` | documento |
| μ10 | `nct_id ↠ (pais, descripcion, institucion, ciudad, entidad, cp)` | la sede **completa** (contraejemplo 4b) |

Comprobaciones en SQL (con `EXCEPT`, como en el deck):

* **Ejemplo pequeño (NCT04467840):** 2 condiciones × 2 sedes en México × 2 fases = 8 tuplas en 1NF. La reunión de las
  tres proyecciones devuelve las 8 y `EXCEPT` muestra **0 tuplas inventadas**.
* **Global:** `nct_id ↠ condicion` sobre la relación (estudio, condición, sede mexicana) de 28,548 tuplas: **0 tuplas
  cruzadas faltantes**.
* **Contraejemplo 4a:** si se separara el tipo de intervención de su nombre, la reunión inventaría **2,893 tuplas** →
  `nct_id ↠ tipo` no vale; el par (tipo, nombre) es la unidad multivaluada.
* **Contraejemplo 4b:** si se separara la ciudad de la institución, se inventarían **45,671 tuplas** → institución,
  ciudad, entidad y CP describen a la *misma* sede.
* **FMVD1:** toda DF implica una DMV (deck, Prop. 9.4): `nct_id → titulo ⟹ nct_id ↠ titulo`, con 0 tuplas
  faltantes; no obliga a nada nuevo porque `nct_id` es superclave de `estudio`.

### 4.5 Del CSV a 4NF, paso a paso

**Paso 0 · 1NF y relación universal.** El CSV no está en 1NF tal como se usa: 10 columnas guardan listas y `Study
Design` guarda 6 valores (deck, parte 7: un valor es atómico si la base lo usa como un solo valor). Atomizar todo en una
sola tabla es la *relación universal* que supone el enfoque de descomposición (*pure URA*, Abiteboul et al., §11.2,
p. 252). Esa relación tiene una tupla por cada combinación de los elementos de las listas de cada estudio:
**≈ 1.04 × 10⁹ tuplas** (el peor estudio, NCT04518410, aporta 4.06 × 10⁸). Su única clave es el conjunto de todos sus
atributos.

**Paso 1 · cortes de Heath → BCNF respecto de las DF.** Teorema de Heath (deck, Teorema 6.4; Abiteboul et al.,
Prop. 8.2.2, p. 164): si `X → Y`, la descomposición en `XY` y `X(U − Y)` es sin pérdida. Aplicamos el algoritmo de
descomposición en BCNF (deck, Algoritmo 8.1; Abiteboul et al., Algoritmo 11.2.7, p. 255) con cada σ cuyo lado
izquierdo no es superclave de la relación que la contiene:

| Corte | Por | Sale la tabla | Queda |
| --- | --- | --- | --- |
| 1.1 | σ4, σ5 | `entidad_federativa(clave, nombre, abreviatura, poblacion_2020)` | `clave_entidad` en las sedes |
| 1.2 | σ3 | `sede(pais, descripcion)` + `sede_mexico(sede, institucion, ciudad, cp)` y `ciudad(clave_entidad, nombre)` (ρ4) | `(nct_id, sede)` |
| 1.3 | σ2 | `organizacion(nombre, clase)` | `patrocinador` en `estudio` |
| 1.4 | σ1 | `estudio(nct_id, …20 atributos)` | `nct_id` + las listas |
| 1.5 | σ6, σ7 | `medida_resultado(nct_id, tipo, orden, descripcion)`, `documento(url, nct_id, tipo, etiqueta)` | `(nct_id, tipo, orden)` y `url`; en el paso 2 sus partes quedan contenidas en estas tablas y se quitan |

Cada tabla resultante está en BCNF: el lado izquierdo de toda DF no trivial que hereda es superclave de la tabla
(deck, Def. 7.10; Abiteboul et al., Def. 11.2.1, p. 251).

**Paso 2 · cortes de Fagin → 4NF.** Lo que queda, `R(nct_id, L1, …, L10)`, está en BCNF (su única clave es la tabla
completa y no tiene DF no triviales) pero **no en 4NF**: `nct_id ↠ Li` es no trivial y `nct_id` no es superclave (deck,
Def. 9.9; Abiteboul et al., Def. 11.2.2, p. 252). El algoritmo de descomposición en 4NF (deck, Algoritmo 9.11) corta
por cada μi: `R` se reemplaza por `(nct_id, Li)` y `(nct_id, resto)`, sin pérdida por el teorema de Fagin. Tras 10 cortes
quedan 10 tablas puente o de lista, cada una con todos sus atributos en la llave y solo DMV triviales: **4NF**.

<p align="center"><img src="docs/figuras/fig08_normalizacion.png" alt="Tamaño de la relación universal frente al esquema en 4NF" width="760"></p>

**Paso 3 · llaves sustitutas, catálogos e integridad referencial.** Las entidades con nombre largo (`condicion`,
`intervencion`, `organizacion`, `sede`, `ciudad`, `pais`) reciben una llave `GENERATED ALWAYS AS IDENTITY` y su nombre
natural queda `UNIQUE` (otra clave candidata). Los dominios con códigos de ClinicalTrials.gov se vuelven tablas de
catálogo con descripción en español. Las llaves foráneas son las **dependencias de inclusión** entre las partes de la
descomposición (Abiteboul et al., Ejemplo 11.2.16, p. 259: `R2[T] ⊆ R1[T]`).

**Paso 4 · verificación.** Todas las σ caben en una sola tabla y la hace cumplir una `PRIMARY KEY` o un `UNIQUE`: la
descomposición **preserva las dependencias** (deck, Def. 6.9), algo que 4NF no garantiza en general (deck, Prop. 8.5).
Y es **sin pérdida** (deck, Def. 6.2; Abiteboul et al., Teorema 11.2.3, p. 253): como `r ⊆ ⋈` siempre vale (deck,
Lema 6.3), basta comprobar con `EXCEPT` que las reuniones no inventen ni pierdan tuplas
([`05_validacion_sin_perdida.sql`](sql/04_normalizacion/05_validacion_sin_perdida.sql)):

| Componente reconstruido | Tuplas inventadas | Tuplas perdidas |
| --- | --- | --- |
| `estudio ⋈ organizacion` | 0 | 0 |
| `estudio_condicion ⋈ condicion` · `estudio_intervencion ⋈ intervencion` · `estudio_colaborador ⋈ organizacion` | 0 · 0 · 0 | 0 · 0 · 0 |
| `estudio_fase` · `estudio_grupo_edad` · `estudio_rol_enmascarado` · `identificador_secundario` | 0 · 0 · 0 · 0 | 0 · 0 · 0 · 0 |
| `medida_resultado` · `documento` | 0 · 0 | 0 · 0 |
| `estudio_sede ⋈ sede ⋈ pais` · `sede_mexico ⋈ ciudad ⋈ entidad_federativa` | 0 · 0 | 0 · 0 |

**Qué se ganó.** La redundancia baja en cada hecho que el CSV repetía:

| Hecho | Copias en la tabla plana | Copias en 4NF |
| --- | --- | --- |
| Clase del patrocinador | 5,884 | 990 |
| Nombre de la condición | 9,351 | 3,730 |
| Intervención (tipo + nombre) | 13,043 | 6,965 |
| Texto de la sede | 537,030 | 305,309 |
| Ciudad y entidad de cada sede mexicana | 19,921 | 194 |

### 4.6 Scripts del esquema normalizado

| Script | Qué hace |
| --- | --- |
| [`01_dependencias_funcionales.sql`](sql/04_normalizacion/01_dependencias_funcionales.sql) | `verificar_df` (PL/pgSQL dinámico) y verificación de σ1–σ7 y ρ1–ρ9 con ejemplos. |
| [`02_dependencias_multivaluadas.sql`](sql/04_normalizacion/02_dependencias_multivaluadas.sql) | Tamaño de la relación universal, teorema de Fagin en el ejemplo y global, contraejemplos 4a/4b y FMVD1. |
| [`03_ddl_esquema_normalizado.sql`](sql/04_normalizacion/03_ddl_esquema_normalizado.sql) | Las 25 tablas con `PRIMARY KEY`, `UNIQUE`, `FOREIGN KEY` (con `ON DELETE CASCADE` en las listas del estudio), `CHECK` de dominio y entre fechas, y comentarios. |
| [`04_carga_normalizada.sql`](sql/04_normalizacion/04_carga_normalizada.sql) | Carga con `INSERT … SELECT` desde `staging` en una sola transacción y `ANALYZE`. |
| [`05_validacion_sin_perdida.sql`](sql/04_normalizacion/05_validacion_sin_perdida.sql) | Validación sin pérdida de los 12 componentes y reducción de redundancia. |

Renglones por tabla: `estudio_sede` 537,030 · `sede` 305,309 · `medida_resultado` 64,111 · `estudio_intervencion`
13,043 · `sede_mexico` 11,468 · `estudio_grupo_edad` 11,136 · `identificador_secundario` 10,188 · `estudio_condicion`
9,351 · `estudio_rol_enmascarado` 8,752 · `intervencion` 6,965 · `estudio` 5,884 · `estudio_fase` 5,473 · `condicion`
3,730 · `documento` 2,422 · `estudio_colaborador` 2,319 · `organizacion` 1,819 · `ciudad` 194 · `pais` 155 ·
catálogos 3–33.

---

## 5. Análisis de resultados (etapa 4)

Las consultas usan la vista [`analisis.v_estudio`](sql/05_extras/02_vistas.sql), que **enriquece** cada estudio a partir
de sus atributos naturales: sector (industria / no industria), año de inicio, duración en meses, registro prospectivo
(registrado ≤ 30 días después de iniciar), días del fin primario a los resultados, aleatorizado, doble ciego o más,
fase mayor, número de sedes, de sedes en México y de países, multinacional y % de sedes en México. La función
`analisis.fn_area_terapeutica` asigna 18 áreas terapéuticas con reglas sobre el nombre de cada condición.

| Consulta | Pregunta | Técnicas |
| --- | --- | --- |
| [A1](sql/06_analisis/01_tendencia_anual.sql) | ¿Cuántos estudios inician cada año y quién los financia? | `FILTER`, `LAG`, promedio móvil, acumulado |
| [A2](sql/06_analisis/02_areas_terapeuticas.sql) · [A3](sql/06_analisis/03_condiciones_principales.sql) | ¿Qué se investiga? | `DENSE_RANK`, `SUM() OVER`, `LAG` de la posición, top-*n* por área |
| [A4](sql/06_analisis/04_patrocinadores.sql) | ¿Qué tan concentrado está el financiamiento? | `RANK`, curva de Pareto, CR4, CR10, HHI |
| [A5](sql/06_analisis/05_geografia_entidades.sql) · [A6](sql/06_analisis/06_ciudades_instituciones.sql) | ¿Dónde se investiga? | estudios por millón, cociente de localización, `NTILE`, `ROW_NUMBER` |
| [A7](sql/06_analisis/07_multinacionalidad.sql) | ¿Qué papel juega México? | `CASE`, `percentile_cont`, participación con ventanas |
| [A8](sql/06_analisis/08_diseno_y_fases.sql) | ¿Cómo se diseñan los estudios? | tabla dinámica con `FILTER` |
| [A9](sql/06_analisis/09_desempeno.sql) | ¿Cuántos terminan antes de tiempo? | `NTILE(4)`, `CUME_DIST`, `percentile_cont` |
| [A10](sql/06_analisis/10_transparencia.sql) | ¿Se registran a tiempo y publican resultados? | promedio móvil, `RANK` sobre tasas |
| [A11](sql/06_analisis/11_covid19.sql) | ¿Qué efecto tuvo la COVID-19? | participación anual, `LAG` |

Todas las tablas completas están en [`docs/resultados/tablas_readme.md`](docs/resultados/tablas_readme.md) y la salida de
cada consulta en `docs/resultados/analisis_*.txt`. Las figuras las genera
[`scripts/generar_figuras.py`](scripts/generar_figuras.py) ejecutando esos mismos archivos SQL.

### 5.1 Tendencia: de 10 estudios en 2000 a ~300 por año

![Tendencia anual](docs/figuras/fig01_tendencia_anual.png)

| Año | Estudios | Industria | % industria | Promedio móvil 3 años |
| --- | --- | --- | --- | --- |
| 2005 | 124 | 107 | 86.3 | 97.7 |
| 2010 | 205 | 149 | 72.7 | 224.0 |
| 2015 | 244 | 161 | 66.0 | 226.3 |
| 2020 | 366 | 172 | 47.0 | 333.0 |
| 2025 | 273 | 163 | 59.7 | 300.0 |

El registro crece rápido entre 2003 y 2008, cuando el ICMJE empieza a exigirlo, y se estabiliza en ~225 estudios por
año en 2009–2016 y en ~310–330 desde 2018. **Lo que cambia es quién investiga**: la industria pasa de más del 80 % antes
de 2010 a cerca del 55–60 %, porque los estudios académicos y de gobierno se multiplican (de 17 en 2005 a 138 en
2024). El pico de 2020 es la COVID-19 (sección 5.7).

### 5.2 Qué se investiga

![Áreas terapéuticas](docs/figuras/fig02_areas_terapeuticas.png)

Metabolismo y endocrinología (sobre todo diabetes tipo 2 y obesidad) fue el área número uno hasta 2019; en 2020–2026
la supera **oncología** (16.9 % de los estudios del periodo). Crecen neurología y salud mental (de 8.9 % a 11.3 %),
mientras que infecciosas (de 9.7 % a 5.7 %) y cardiovascular (12.1 % en los 2000, 8.0 % hoy) pierden peso. Las condiciones más estudiadas dentro de cada área son
diabetes tipo 2 (315 estudios), artritis reumatoide (186), asma (106), cáncer de mama (105) y COVID-19 (145).

### 5.3 Quién financia

![Patrocinadores](docs/figuras/fig03_patrocinadores.png)

| Indicador | Valor |
| --- | --- |
| Patrocinadores distintos | 990 (584 con un solo estudio) |
| CR4 · CR10 | 17.1 % · 34.7 % |
| Índice Herfindahl-Hirschman | 162 (menos de 1,500: no concentrado) |

Nueve de los diez patrocinadores principales son farmacéuticas multinacionales. Las excepciones mexicanas en el top 15
son el Instituto Nacional de Ciencias Médicas y Nutrición Salvador Zubirán (127), el IMSS (113), la Coordinación de
Investigación en Salud (95) y la Universidad de Guadalajara (85).

### 5.4 Dónde se investiga

![Entidades](docs/figuras/fig04_entidades.png)

* **Concentración:** CDMX participa en el 59.8 % de los estudios; CDMX, Jalisco y Nuevo León, en el 83.7 %.
* **Intensidad:** por millón de habitantes destacan CDMX (382), Aguascalientes (363) y Nuevo León (351). El cociente de
  localización de la CDMX es 8.2: tiene 8 veces más estudios de los que le tocarían por población.
* **Rezago:** Chiapas (6.7), Tlaxcala, Campeche y Zacatecas tienen menos de 7 estudios por millón. El Estado de México
  tiene el 13.5 % de la población pero 29 estudios por millón, probablemente porque buena parte de su población
  participa en sedes de la CDMX (zona metropolitana).
* **Ciudades e instituciones:** Ciudad de México, Monterrey (32.3 %) y Guadalajara (31.5 %) encabezan; las instituciones
  con más estudios son el INCMNSZ (208), el Hospital Universitario «Dr. José Eleuterio González» (190) y el INCan (106).
  Ojo: **el 56.2 % de las sedes de la industria están anonimizadas** («Research Site»), contra el 2.3 % del resto.

### 5.5 El papel de México: protagonista o sede menor

![Rol de México](docs/figuras/fig05_rol_mexico.png)

| Sector | Estudios | % multinacionales | Mediana de países | Mediana de sedes | Mediana de sedes en México | Mediana % en México |
| --- | --- | --- | --- | --- | --- | --- |
| Industria | 3,857 | 89.8 | 15 | 89 | 3 | 4.2 |
| No industria | 2,027 | 13.1 | 1 | 1 | 1 | 100 |

Son dos modelos distintos. En la industria, México es **una sede menor dentro de estudios globales**: en el 76.3 % de
sus estudios, México tiene menos del 10 % de las sedes. En la investigación académica y de gobierno, México es el
protagonista: el 86.9 % de esos estudios se hacen solo en el país. Los países con los que más estudios se comparten son
EE. UU. (52.2 %), España (38.8 %), Alemania (37.2 %), Canadá (35.9 %), Polonia y Argentina.

### 5.6 Diseño, desempeño y transparencia

**Diseño (A8).** El 67.9 % de los estudios de la industria son de fase 3 (la etapa de confirmación previa al registro
sanitario), contra 16.2 % del resto, donde predominan los estudios sin fase (53.5 %). Entre los intervencionales, la
industria aleatoriza el 83.6 % y usa doble ciego o más en el 63.0 %, con una mediana de 445 participantes; los no
industriales, 77.9 %, 41.7 % y 60 participantes. Los no industriales estudian más procedimientos, suplementos e
intervenciones conductuales.

**Desempeño (A9).** Entre los estudios cerrados, terminan o se retiran antes de completarse el 20.7 % de los de fase 2
de la industria y el 15.2 % de los de fase 3; en los no industriales de fase 3, el 22.4 %. Un estudio completado de
fase 3 de la industria dura 38 meses (mediana). La terminación anticipada no depende mucho del tamaño (cuartiles de
participantes: 14.4 %, 15.0 %, 11.2 % y 12.4 %).

**Transparencia (A10).**

![Transparencia](docs/figuras/fig06_transparencia.png)

| Sector | Estudios elegibles | Con resultados | % | Mediana de días del fin primario a resultados |
| --- | --- | --- | --- | --- |
| Industria | 2,477 | 2,004 | 80.9 | 478 |
| No industria | 369 | 75 | 20.3 | 503 |

*Elegibles:* intervencionales de fase 2 a 4, completados o terminados, con fin primario al menos 12 meses antes del
corte (el plazo de la ley FDAAA 801). El registro prospectivo de la industria pasó de 38 % en 2005 a cerca del 90 %; el
de los no industriales llegó a 45 %. Los mejores patrocinadores (≥ 15 estudios elegibles) publican más del 95 %; el
IMSS, el INCMNSZ y el Hospital Universitario de Monterrey publican el 10 % o menos. La fecha disponible es la de
*publicación* tras la revisión de la NLM, no la de envío, así que los plazos están sobreestimados.

### 5.7 El efecto COVID-19

![COVID-19](docs/figuras/fig07_covid19.png)

En 2020, 126 de los 366 estudios que iniciaron (34.4 %) fueron de COVID-19, y los demás cayeron de 307 a 240. En 2021 ya
fueron el 15.3 % y desde 2023 el 1 %. Los de la industria fueron sobre todo de fase 3 (49 de 77); los académicos, sobre
todo sin fase (67 de 130): observacionales o sin fase asignada.

### 5.8 Relevancia para el objetivo

El análisis responde la pregunta del proyecto con evidencia reproducible: la investigación clínica registrada en México
**crece y se diversifica**, pero sigue **concentrada en tres entidades** y, en su mayor parte, **definida desde fuera**:
la industria usa a México como una sede menor de estudios globales. La investigación nacional es más pequeña, menos
cegada y mucho menos transparente: solo uno de cada cinco estudios académicos concluidos publica resultados en el
registro. Estos indicadores pueden apoyar decisiones de política pública, como fortalecer la investigación fuera de
CDMX, Jalisco y Nuevo León y exigir la publicación de resultados a los estudios financiados con recursos públicos.

---

## 6. Extras con los temas del curso

| Tema del curso | Dónde | Qué se hizo |
| --- | --- | --- |
| Programación en el motor con PL/pgSQL | [`03_funciones_apoyo.sql`](sql/01_staging/03_funciones_apoyo.sql), [`01_dependencias_funcionales.sql`](sql/04_normalizacion/01_dependencias_funcionales.sql) | `perfil_columnas` y `verificar_df` construyen SQL dinámico con `format(%I, %L)` y `RETURN QUERY EXECUTE`; la búsqueda de lugares combina prioridades y Levenshtein. |
| Vistas y vistas materializadas | [`02_vistas.sql`](sql/05_extras/02_vistas.sql) | `v_estudio`, `v_estudio_area`, `v_sede_mexico` y la materializada `mv_resumen_entidad` con índice único para `REFRESH MATERIALIZED VIEW CONCURRENTLY` (la API la refresca en `POST /analisis/entidades/refrescar`). |
| Índices | [`01_indices.sql`](sql/05_extras/01_indices.sql) | Método del deck: hipótesis → `EXPLAIN (ANALYZE, BUFFERS)` dentro de `BEGIN … ROLLBACK` → crear → medir. Buscar los estudios de una sede pasó de un *Seq Scan* de 31.6 ms (2,903 búferes) a un *Bitmap Index Scan* de 0.11 ms (10 búferes). Se indexan las 13 llaves foráneas que no encabezan una llave primaria. |
| Disparadores y auditoría inmutable | [`03_auditoria.sql`](sql/05_extras/03_auditoria.sql) | Una función universal (`TG_TABLE_NAME`, `TG_OP`, `to_jsonb(OLD/NEW)`) enlazada a las 25 tablas con un ciclo `DO`. La bitácora guarda el antes, el después, el usuario, la aplicación y el número de transacción; otro disparador impide `UPDATE`, `DELETE` y `TRUNCATE` sobre ella. |
| Transacciones (ACID) | carga normalizada y API | La carga en 4NF es una sola transacción; en la API cada petición es una transacción (`with conn.transaction()`). |

---

## 7. API REST con FastAPI (etapa 5)

CRUD sobre **las 25 tablas** del esquema normalizado: 134 operaciones generadas a partir de una especificación de cada
tabla ([`api/app/tablas.py`](api/app/tablas.py)) que replica el DDL, más 6 consultas de solo lectura.

### 7.1 Configurar el entorno de Python

Requiere Python 3.10 o superior y la base `ensayos_mx` ya construida (sección 8).

```bash
cd api
python -m venv .venv
source .venv/bin/activate           # Windows: .venv\Scripts\activate
pip install -r requirements.txt
```

La conexión se configura con las variables estándar de PostgreSQL (por defecto, las del entorno del curso):

```bash
export PGHOST=localhost PGPORT=5423 PGUSER=postgres PGPASSWORD=password PGDATABASE=ensayos_mx
# o una sola variable: export DATABASE_URL=postgresql://postgres:password@localhost:5423/ensayos_mx
```

### 7.2 Ejecutar el servicio

```bash
uvicorn app.main:app --reload --port 8000
```

* Documentación interactiva (Swagger): <http://localhost:8000/docs> · ReDoc: <http://localhost:8000/redoc>
* Esquema OpenAPI: <http://localhost:8000/openapi.json>
* Salud del servicio: <http://localhost:8000/salud>
* Con Docker: `docker compose --profile api up -d api` (ver sección 8).

### 7.3 Rutas

Para cada tabla se generan las mismas seis operaciones; `<llave>` tiene un segmento por columna de la llave primaria.

| Método | Ruta | Operación | Respuesta |
| --- | --- | --- | --- |
| `GET` | `/<recurso>?limite=50&desplazamiento=0&<filtros>&buscar=` | Lista paginada; filtros de igualdad y búsqueda sin acentos ni mayúsculas | `200` `{total, limite, desplazamiento, datos}` |
| `GET` | `/<recurso>/<llave>` | Un renglón | `200` · `404` |
| `POST` | `/<recurso>` | Alta | `201` + encabezado `Location` |
| `PUT` | `/<recurso>/<llave>` | Reemplaza todas las columnas que no son llave | `200` · `404` |
| `PATCH` | `/<recurso>/<llave>` | Modifica solo las columnas enviadas | `200` · `404` |
| `DELETE` | `/<recurso>/<llave>` | Baja | `204` · `404` · `409` |

| Grupo | Recursos (llave) |
| --- | --- |
| Catálogos | `/estatus-estudio` (codigo) · `/tipos-estudio` · `/clases-organizacion` · `/fases` · `/grupos-edad` · `/tipos-intervencion` |
| Geografía | `/paises` (pais_id) · `/entidades` (clave) · `/ciudades` (ciudad_id) |
| Estudios y organizaciones | `/organizaciones` (organizacion_id) · `/estudios` (nct_id) |
| Listas del estudio | `/condiciones` · `/intervenciones` · `/estudio-condiciones/{nct_id}/{condicion_id}` · `/estudio-intervenciones/{nct_id}/{intervencion_id}` · `/estudio-colaboradores/{nct_id}/{organizacion_id}` · `/estudio-fases/{nct_id}/{fase_codigo}` · `/estudio-grupos-edad/{nct_id}/{grupo_codigo}` · `/estudio-roles-enmascarados/{nct_id}/{rol}` · `/identificadores-secundarios/{nct_id}/{identificador}` · `/medidas-resultado/{nct_id}/{tipo}/{orden}` · `/documentos/{url}` |
| Sedes | `/sedes` (sede_id) · `/sedes-mexico` (sede_id) · `/estudio-sedes/{nct_id}/{sede_id}` |
| Consultas | `GET /estudios/{nct_id}/detalle` (reconstruye el registro original desde las tablas en 4NF) · `GET /analisis/entidades` · `POST /analisis/entidades/refrescar` · `GET /analisis/estudios` · `GET /auditoria/bitacora` |

Las tablas puente (todas sus columnas son llave) no tienen `PUT`/`PATCH`: un cambio es una baja más un alta. Las llaves
con `/` (algunos identificadores y las URL de los documentos) viajan codificadas (`%2F`).

**Errores.** La base de datos es la autoridad: la API traduce sus errores a HTTP con el mensaje, el `SQLSTATE` y el
nombre de la restricción.

| Error de PostgreSQL | HTTP | Ejemplo |
| --- | --- | --- |
| `23505` llave duplicada | `409` | dar de alta otra vez la misma condición |
| `23503` llave foránea | `409` | un estudio con un patrocinador que no existe; borrar la fase `PHASE3`, que usan 2,732 estudios |
| `23514` `CHECK` · `23502` `NOT NULL` · `22xxx` datos | `422` | `fecha_fin` anterior a `fecha_inicio` (`ck_estudio_fin_vs_inicio`) |
| Validación de Pydantic | `422` | `nct_id` sin el patrón `^NCT\d{8}$`, columna desconocida, valor fuera del dominio |

### 7.4 Consumir la API

```bash
# Listar con filtros y paginación
curl "http://localhost:8000/estudios?estatus_codigo=RECRUITING&limite=5"
curl "http://localhost:8000/condiciones?buscar=diabetes"

# El estudio con todas sus listas (condiciones, intervenciones, fases, sedes, ...)
curl "http://localhost:8000/estudios/NCT04467840/detalle"

# Alta, modificación y baja
curl -X POST http://localhost:8000/condiciones -H "Content-Type: application/json" \
     -d '{"nombre": "Enfermedad de prueba"}'                       # -> 201 {"condicion_id": 3731, ...}
# (el id lo asigna PostgreSQL; 3731 en una base recién construida)
curl -X PATCH http://localhost:8000/condiciones/3731 -H "Content-Type: application/json" \
     -d '{"nombre": "Enfermedad de prueba corregida"}'
curl -X DELETE http://localhost:8000/condiciones/3731              # -> 204

# Asociar una fase a un estudio (llave compuesta)
curl -X POST http://localhost:8000/estudio-fases -H "Content-Type: application/json" \
     -d '{"nct_id": "NCT04467840", "fase_codigo": "PHASE3"}'

# Los cambios quedaron en la bitácora inmutable
curl "http://localhost:8000/auditoria/bitacora?tabla=condicion&limite=3"
```

Desde Python:

```python
import httpx
r = httpx.get("http://localhost:8000/analisis/entidades", params={"orden": "por_millon"})
for e in r.json()[:3]:
    print(e["entidad"], e["estudios_por_millon_hab"])
```

### 7.5 Pruebas

```bash
cd api && pytest
```

Las 11 pruebas ([`api/tests/test_api.py`](api/tests/test_api.py)) corren contra la base real: lectura paginada, filtros,
validación, CRUD con llave natural, con identidad y compuesta, un estudio completo con sus listas y su sede mexicana,
restricciones de la base (CHECK, FK, NOT NULL), auditoría y análisis. Cada prueba borra lo que crea; los movimientos
quedan en la bitácora, que es inmutable por diseño.

---

## 8. Replicación

**Opción A: el entorno del curso** (PostgreSQL 18 en `localhost:5423`, `postgres`/`password`). Desde la raíz del
repositorio:

```bash
bash scripts/reconstruir_todo.sh        # ~1.5 min; guarda la salida de cada script en docs/resultados/
```

Para otro servidor, basta cambiar las variables: `PGHOST=… PGPORT=5432 PGUSER=… PGPASSWORD=… bash scripts/reconstruir_todo.sh`.

**Opción B: Docker.**

```bash
docker compose up -d db
docker compose exec db bash -c "cd /proyecto && PGPORT=5432 bash scripts/reconstruir_todo.sh"
docker compose --profile api up -d api  # http://localhost:8000/docs
```

**Figuras y diagrama** (opcional; ya están en el repositorio):

```bash
pip install -r scripts/requirements-figuras.txt
python scripts/generar_figuras.py && python scripts/generar_er.py   # el diagrama PNG/SVG requiere Graphviz
```

**Datos frescos** (opcional): `python scripts/descargar_datos.py` vuelve a descargar el CSV. Los números de este README
corresponden al corte del 2026-12-01; con otro corte cambiarán ligeramente.

Probado con PostgreSQL 18.7, Python 3.13, FastAPI 0.165, psycopg 3.3 y pydantic 2.13. Al terminar, el script imprime
la validación sin pérdida (12 componentes «sin pérdida»).

---

## 9. Presentación final

Las 20 diapositivas de la exposición, de los datos a la API, también en
[PDF](docs/presentacion/presentacion.pdf) y como imágenes en [`docs/presentacion/`](docs/presentacion/). Haz clic en
una diapositiva para verla en tamaño completo.

<table>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_01.png"><img src="docs/presentacion/diapositiva_01.png" alt="Diapositiva 1: Portada" width="420"></a><br><sub>1. Portada</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_02.png"><img src="docs/presentacion/diapositiva_02.png" alt="Diapositiva 2: La pregunta" width="420"></a><br><sub>2. La pregunta</sub></td>
</tr>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_03.png"><img src="docs/presentacion/diapositiva_03.png" alt="Diapositiva 3: Los datos" width="420"></a><br><sub>3. Los datos</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_04.png"><img src="docs/presentacion/diapositiva_04.png" alt="Diapositiva 4: Cómo lo construimos" width="420"></a><br><sub>4. Cómo lo construimos</sub></td>
</tr>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_05.png"><img src="docs/presentacion/diapositiva_05.png" alt="Diapositiva 5: Análisis exploratorio con SQL" width="420"></a><br><sub>5. Análisis exploratorio con SQL</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_06.png"><img src="docs/presentacion/diapositiva_06.png" alt="Diapositiva 6: Limpieza: la geografía" width="420"></a><br><sub>6. Limpieza: la geografía</sub></td>
</tr>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_07.png"><img src="docs/presentacion/diapositiva_07.png" alt="Diapositiva 7: Dependencias funcionales y multivaluadas" width="420"></a><br><sub>7. Dependencias funcionales y multivaluadas</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_08.png"><img src="docs/presentacion/diapositiva_08.png" alt="Diapositiva 8: Por qué llegar a 4NF" width="420"></a><br><sub>8. Por qué llegar a 4NF</sub></td>
</tr>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_09.png"><img src="docs/presentacion/diapositiva_09.png" alt="Diapositiva 9: De la relación universal a 25 tablas" width="420"></a><br><sub>9. De la relación universal a 25 tablas</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_10.png"><img src="docs/presentacion/diapositiva_10.png" alt="Diapositiva 10: El esquema en 4NF" width="420"></a><br><sub>10. El esquema en 4NF</sub></td>
</tr>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_11.png"><img src="docs/presentacion/diapositiva_11.png" alt="Diapositiva 11: Sin pérdida y con menos redundancia" width="420"></a><br><sub>11. Sin pérdida y con menos redundancia</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_12.png"><img src="docs/presentacion/diapositiva_12.png" alt="Diapositiva 12: Hallazgo 1 · quién investiga" width="420"></a><br><sub>12. Hallazgo 1 · quién investiga</sub></td>
</tr>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_13.png"><img src="docs/presentacion/diapositiva_13.png" alt="Diapositiva 13: Hallazgo 2 · el papel de México" width="420"></a><br><sub>13. Hallazgo 2 · el papel de México</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_14.png"><img src="docs/presentacion/diapositiva_14.png" alt="Diapositiva 14: Hallazgo 3 · dónde se investiga" width="420"></a><br><sub>14. Hallazgo 3 · dónde se investiga</sub></td>
</tr>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_15.png"><img src="docs/presentacion/diapositiva_15.png" alt="Diapositiva 15: Hallazgo 4 · transparencia" width="420"></a><br><sub>15. Hallazgo 4 · transparencia</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_16.png"><img src="docs/presentacion/diapositiva_16.png" alt="Diapositiva 16: Hallazgo 5 · COVID-19" width="420"></a><br><sub>16. Hallazgo 5 · COVID-19</sub></td>
</tr>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_17.png"><img src="docs/presentacion/diapositiva_17.png" alt="Diapositiva 17: Lo que el motor hace por nosotros" width="420"></a><br><sub>17. Lo que el motor hace por nosotros</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_18.png"><img src="docs/presentacion/diapositiva_18.png" alt="Diapositiva 18: API REST con FastAPI" width="420"></a><br><sub>18. API REST con FastAPI</sub></td>
</tr>
<tr>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_19.png"><img src="docs/presentacion/diapositiva_19.png" alt="Diapositiva 19: Conclusiones" width="420"></a><br><sub>19. Conclusiones</sub></td>
<td align="center" width="50%"><a href="docs/presentacion/diapositiva_20.png"><img src="docs/presentacion/diapositiva_20.png" alt="Diapositiva 20: Cómo replicar el proyecto" width="420"></a><br><sub>20. Cómo replicar el proyecto</sub></td>
</tr>
</table>

---

## 10. Referencias

* Abiteboul, S., Hull, R. y Vianu, V. (1995). *Foundations of Databases*. Addison-Wesley. Caps. 8 (dependencias
  funcionales y de unión) y 11 (formas normales y descomposición).
* Deck del curso *Normalización* (definiciones, teoremas de Heath y de Fagin, algoritmos 8.1 y 9.11) y decks de
  *Definición y modificación de datos en SQL*, *Consultas SQL*, *Programación en el motor con PL/pgSQL*, *Vistas y
  vistas materializadas*, *Índices en PostgreSQL 18* y *Disparadores (triggers) y auditoría inmutable*.
* ClinicalTrials.gov. [API v2](https://clinicaltrials.gov/data-api/api) ·
  [Definiciones de los elementos de datos](https://clinicaltrials.gov/policy/protocol-definitions) ·
  [Términos y condiciones](https://clinicaltrials.gov/about-site/terms-conditions) ·
  [Requisitos de la regla final de FDAAA 801](https://clinicaltrials.gov/policy/fdaaa-801-final-rule).
* International Committee of Medical Journal Editors. [Clinical trials registration](https://www.icmje.org/about-icmje/faqs/clinical-trials-registration/).
* INEGI. [Censo de Población y Vivienda 2020](https://www.inegi.org.mx/programas/ccpv/2020/) (población por entidad).
* Correos de México. [Catálogo nacional de códigos postales (SEPOMEX)](https://www.correosdemexico.gob.mx/SSLServicios/ConsultaCP/CodigoPostal_Exportar.aspx).
* Documentación de [PostgreSQL 18](https://www.postgresql.org/docs/18/), [FastAPI](https://fastapi.tiangolo.com/) y
  [psycopg 3](https://www.psycopg.org/psycopg3/docs/).
