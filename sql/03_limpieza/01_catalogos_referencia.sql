-- =====================================================================
-- 01_catalogos_referencia.sql                  Etapa 2 · Limpieza (SQL)
-- Catálogos de referencia para estandarizar la geografía de las sedes en
-- México. El CSV trae cada sede como un solo texto ("Institución, Ciudad,
-- Estado, CP, País") con componentes opcionales, comas dentro del nombre
-- de la institución, abreviaturas ("D.F.", "N.L.", "Jal."), traducciones
-- ("State of Mexico") y errores de dedo ("Guadajalara", "Mexicalli").
--
-- La estandarización se hace con tablas de consulta (crosswalks) escritas
-- en SQL:
--   ref_entidad      32 entidades federativas (clave INEGI) + población 2020
--   ref_cp_prefijo   prefijo de 2 dígitos del código postal -> entidad
--   ref_lugar        nombres canónicos y variantes de entidades y ciudades
--   ref_regla_geo    expresiones regulares para familias de variantes
-- y funciones que deciden si un componente es genérico o una institución.
--
-- Fuentes: claves y población: INEGI, Censo de Población y Vivienda 2020
-- (Presentación de resultados por entidad, "Población total").
-- Prefijos postales: Servicio Postal Mexicano (SEPOMEX), rangos por estado.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Países válidos (nombres tal como los escribe ClinicalTrials.gov).
--    Sirve para reconocer el último componente de una sede; un elemento
--    cuyo final no es un país es un fragmento o un texto sin ubicación.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.ref_pais CASCADE;
CREATE TABLE staging.ref_pais (nombre text PRIMARY KEY);
INSERT INTO staging.ref_pais (nombre) VALUES
 ('Albania'), ('Algeria'), ('Andorra'), ('Argentina'), ('Armenia'), ('Australia'), ('Austria'),
 ('Azerbaijan'), ('Bahrain'), ('Bangladesh'), ('Belarus'), ('Belgium'), ('Belize'), ('Benin'),
 ('Bermuda'), ('Bolivia'), ('Bosnia and Herzegovina'), ('Botswana'), ('Brazil'), ('Brunei'),
 ('Bulgaria'), ('Burkina Faso'), ('Burma'), ('Cambodia'), ('Cameroon'), ('Canada'),
 ('Cayman Islands'), ('Chile'), ('China'), ('Colombia'), ('Costa Rica'), ('Croatia'), ('Cuba'),
 ('Cyprus'), ('Czechia'), ('Côte d’Ivoire'), ('Democratic Republic of the Congo'), ('Denmark'),
 ('Dominican Republic'), ('Ecuador'), ('Egypt'), ('El Salvador'), ('Estonia'), ('Ethiopia'),
 ('Fiji'), ('Finland'), ('France'), ('Gabon'), ('Georgia'), ('Germany'), ('Ghana'), ('Greece'),
 ('Grenada'), ('Guadeloupe'), ('Guam'), ('Guatemala'), ('Guinea'), ('Haiti'), ('Honduras'),
 ('Hong Kong'), ('Hungary'), ('Iceland'), ('India'), ('Indonesia'), ('Iran'), ('Iraq'),
 ('Ireland'), ('Israel'), ('Italy'), ('Jamaica'), ('Japan'), ('Jordan'), ('Kazakhstan'),
 ('Kenya'), ('Kuwait'), ('Kyrgyzstan'), ('Latvia'), ('Lebanon'), ('Liberia'), ('Libya'),
 ('Lithuania'), ('Luxembourg'), ('Malawi'), ('Malaysia'), ('Mali'), ('Malta'), ('Martinique'),
 ('Mauritius'), ('Mexico'), ('Moldova'), ('Monaco'), ('Mongolia'), ('Montenegro'), ('Morocco'),
 ('Mozambique'), ('Nepal'), ('Netherlands'), ('New Zealand'), ('Nicaragua'), ('Nigeria'),
 ('Niue'), ('North Macedonia'), ('Norway'), ('Oman'), ('Pakistan'), ('Panama'), ('Paraguay'),
 ('Peru'), ('Philippines'), ('Poland'), ('Portugal'), ('Puerto Rico'), ('Qatar'),
 ('Republic of the Congo'), ('Romania'), ('Russia'), ('Rwanda'), ('Saudi Arabia'), ('Senegal'),
 ('Serbia'), ('Serbia and Montenegro'), ('Sierra Leone'), ('Singapore'), ('Slovakia'),
 ('Slovenia'), ('South Africa'), ('South Korea'), ('Spain'), ('Sri Lanka'), ('Sudan'),
 ('Suriname'), ('Sweden'), ('Switzerland'), ('Syria'), ('Taiwan'), ('Tanzania'), ('Thailand'),
 ('The Bahamas'), ('The Gambia'), ('Tunisia'), ('Turkey (Türkiye)'), ('Uganda'), ('Ukraine'),
 ('United Arab Emirates'), ('United Kingdom'), ('United States'), ('Uruguay'), ('Uzbekistan'),
 ('Venezuela'), ('Vietnam'), ('Virgin Islands'), ('Yemen'), ('Zambia'), ('Zimbabwe');

-- ---------------------------------------------------------------------
-- 1. Entidades federativas
--    tipo_nombre = 'A' cuando la capital se llama igual que el estado
--    (p. ej. Aguascalientes): ese texto es ambiguo entre ciudad y estado.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.ref_entidad CASCADE;
CREATE TABLE staging.ref_entidad (
    clave           char(2) PRIMARY KEY,
    nombre          text    NOT NULL UNIQUE,
    abreviatura     text    NOT NULL UNIQUE,
    capital         text    NOT NULL,
    tipo_nombre     char(1) NOT NULL CHECK (tipo_nombre IN ('E', 'A')),
    poblacion_2020  integer NOT NULL CHECK (poblacion_2020 > 0)
);

INSERT INTO staging.ref_entidad VALUES
 ('01', 'Aguascalientes',      'AGS',   'Aguascalientes',      'A',  1425607),
 ('02', 'Baja California',     'BC',    'Mexicali',            'E',  3769020),
 ('03', 'Baja California Sur', 'BCS',   'La Paz',              'E',   798447),
 ('04', 'Campeche',            'CAMP',  'Campeche',            'A',   928363),
 ('05', 'Coahuila',            'COAH',  'Saltillo',            'E',  3146771),
 ('06', 'Colima',              'COL',   'Colima',              'A',   731391),
 ('07', 'Chiapas',             'CHIS',  'Tuxtla Gutiérrez',    'E',  5543828),
 ('08', 'Chihuahua',           'CHIH',  'Chihuahua',           'A',  3741869),
 ('09', 'Ciudad de México',    'CDMX',  'Ciudad de México',    'A',  9209944),
 ('10', 'Durango',             'DGO',   'Durango',             'A',  1832650),
 ('11', 'Guanajuato',          'GTO',   'Guanajuato',          'A',  6166934),
 ('12', 'Guerrero',            'GRO',   'Chilpancingo',        'E',  3540685),
 ('13', 'Hidalgo',             'HGO',   'Pachuca',             'E',  3082841),
 ('14', 'Jalisco',             'JAL',   'Guadalajara',         'E',  8348151),
 ('15', 'Estado de México',    'MEX',   'Toluca',              'E', 16992418),
 ('16', 'Michoacán',           'MICH',  'Morelia',             'E',  4748846),
 ('17', 'Morelos',             'MOR',   'Cuernavaca',          'E',  1971520),
 ('18', 'Nayarit',             'NAY',   'Tepic',               'E',  1235456),
 ('19', 'Nuevo León',          'NL',    'Monterrey',           'E',  5784442),
 ('20', 'Oaxaca',              'OAX',   'Oaxaca',              'A',  4132148),
 ('21', 'Puebla',              'PUE',   'Puebla',              'A',  6583278),
 ('22', 'Querétaro',           'QRO',   'Querétaro',           'A',  2368467),
 ('23', 'Quintana Roo',        'QROO',  'Chetumal',            'E',  1857985),
 ('24', 'San Luis Potosí',     'SLP',   'San Luis Potosí',     'A',  2822255),
 ('25', 'Sinaloa',             'SIN',   'Culiacán',            'E',  3026943),
 ('26', 'Sonora',              'SON',   'Hermosillo',          'E',  2944840),
 ('27', 'Tabasco',             'TAB',   'Villahermosa',        'E',  2402598),
 ('28', 'Tamaulipas',          'TAMPS', 'Ciudad Victoria',     'E',  3527735),
 ('29', 'Tlaxcala',            'TLAX',  'Tlaxcala',            'A',  1342977),
 ('30', 'Veracruz',            'VER',   'Xalapa',              'A',  8062579),
 ('31', 'Yucatán',             'YUC',   'Mérida',              'E',  2320898),
 ('32', 'Zacatecas',           'ZAC',   'Zacatecas',           'A',  1622138);

-- Control: la suma debe ser la población nacional del Censo 2020.
DO $$
BEGIN
    IF (SELECT sum(poblacion_2020) FROM staging.ref_entidad) <> 126014024 THEN
        RAISE EXCEPTION 'La población por entidad no suma 126 014 024';
    END IF;
END $$;

-- ---------------------------------------------------------------------
-- 2. Prefijo postal (2 dígitos) -> entidad (rangos de SEPOMEX).
--    Se genera con generate_series a partir de los rangos de cada estado.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.ref_cp_prefijo CASCADE;
CREATE TABLE staging.ref_cp_prefijo (
    prefijo char(2) PRIMARY KEY,
    clave   char(2) NOT NULL REFERENCES staging.ref_entidad (clave)
);

INSERT INTO staging.ref_cp_prefijo (prefijo, clave)
SELECT lpad(g::text, 2, '0'), r.clave
  FROM (VALUES ('09', 1, 16), ('01', 20, 20), ('02', 21, 22), ('03', 23, 23),
               ('04', 24, 24), ('05', 25, 27), ('06', 28, 28), ('07', 29, 30),
               ('08', 31, 33), ('10', 34, 35), ('11', 36, 38), ('12', 39, 41),
               ('13', 42, 43), ('14', 44, 49), ('15', 50, 57), ('16', 58, 61),
               ('17', 62, 62), ('18', 63, 63), ('19', 64, 67), ('20', 68, 71),
               ('21', 72, 75), ('22', 76, 76), ('23', 77, 77), ('24', 78, 79),
               ('25', 80, 82), ('26', 83, 85), ('27', 86, 86), ('28', 87, 89),
               ('29', 90, 90), ('30', 91, 96), ('31', 97, 97), ('32', 98, 99))
       AS r (clave, desde, hasta),
       generate_series(r.desde, r.hasta) AS g;

-- ---------------------------------------------------------------------
-- 3. Lugares: nombres canónicos y variantes.
--    tipo 'E' = solo estado; 'C' = ciudad (implica su estado);
--    'A' = ambiguo estado/capital homónima.
--    La columna k guarda la forma normalizada (staging.fn_clave) que se
--    compara contra cada componente del texto de la sede.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.ref_lugar CASCADE;
CREATE TABLE staging.ref_lugar (
    alias   text    NOT NULL,
    k       text    NOT NULL,
    clave   char(2) NOT NULL REFERENCES staging.ref_entidad (clave),
    ciudad  text,
    tipo    char(1) NOT NULL CHECK (tipo IN ('E', 'C', 'A')),
    PRIMARY KEY (k)
);

-- 3a. Estados: nombre oficial de ref_entidad (los homónimos de su capital son 'A').
INSERT INTO staging.ref_lugar (alias, k, clave, ciudad, tipo)
SELECT nombre, staging.fn_clave(nombre), clave,
       CASE tipo_nombre WHEN 'A' THEN capital END, tipo_nombre
  FROM staging.ref_entidad
 WHERE clave <> '15';          -- "México" a secas es ambiguo (país/estado/capital)

-- 3b. Variantes de estados (nombres largos, en inglés y abreviaturas).
INSERT INTO staging.ref_lugar (alias, k, clave, ciudad, tipo)
SELECT a, staging.fn_clave(a), c, NULL, 'E'
  FROM (VALUES
   ('AGS', '01'), ('Baja California Norte', '02'), ('Estado de Baja California', '02'),
   ('BC', '02'), ('B.C.', '02'), ('BCS', '03'), ('B.C.S.', '03'), ('Coahuila de Zaragoza', '05'),
   ('Coah', '05'), ('Chis', '07'), ('Chih', '08'), ('Chh', '08'), ('Distrito Federal', '09'),
   ('Federal District', '09'), ('DF', '09'), ('D.F.', '09'), ('Dgo', '10'), ('Gto', '11'),
   ('Gt', '11'), ('Gro', '12'), ('Hgo', '13'), ('Jal', '14'), ('Jalisco State', '14'),
   ('Estado de México', '15'), ('State of Mexico', '15'), ('Edo. de México', '15'),
   ('Edo Mex', '15'), ('Edomex', '15'), ('EMEX', '15'), ('Michoacán de Ocampo', '16'),
   ('Mich', '16'), ('Mor', '17'), ('Nay', '18'), ('N.L.', '19'), ('NL', '19'), ('NLE', '19'),
   ('Oax', '20'), ('Pue', '21'), ('Qro', '22'), ('QRoo', '23'), ('Q. Roo', '23'),
   ('Sin', '25'), ('Son', '26'), ('Tab', '27'), ('Tamps', '28'), ('Tlax', '29'),
   ('Veracruz de Ignacio de la Llave', '30'), ('Veracruz Ignacio de la Llave', '30'),
   ('Yuc', '31'), ('Zac', '32')) AS v (a, c)
ON CONFLICT (k) DO NOTHING;

-- 3c. Ciudades (y alcaldías / colonias de la CDMX) con su entidad.
INSERT INTO staging.ref_lugar (alias, k, clave, ciudad, tipo)
SELECT a, staging.fn_clave(a), c, ciudad, 'C'
  FROM (VALUES
   -- Ciudad de México: nombres, alcaldías y colonias frecuentes
   ('Ciudad de México', '09', 'Ciudad de México'), ('Mexico City', '09', 'Ciudad de México'),
   ('CDMX', '09', 'Ciudad de México'), ('Tlalpan', '09', 'Ciudad de México'),
   ('Coyoacán', '09', 'Ciudad de México'), ('Cuauhtémoc', '09', 'Ciudad de México'),
   ('Benito Juárez', '09', 'Ciudad de México'), ('Miguel Hidalgo', '09', 'Ciudad de México'),
   ('Azcapotzalco', '09', 'Ciudad de México'), ('Iztapalapa', '09', 'Ciudad de México'),
   ('Iztacalco', '09', 'Ciudad de México'), ('Gustavo A. Madero', '09', 'Ciudad de México'),
   ('Gustavo Adolfo Madero', '09', 'Ciudad de México'), ('Álvaro Obregón', '09', 'Ciudad de México'),
   ('Cuajimalpa', '09', 'Ciudad de México'), ('Cuajimalpa de Morelos', '09', 'Ciudad de México'),
   ('La Magdalena Contreras', '09', 'Ciudad de México'), ('Magdalena Contreras', '09', 'Ciudad de México'),
   ('Milpa Alta', '09', 'Ciudad de México'), ('Tláhuac', '09', 'Ciudad de México'),
   ('Xochimilco', '09', 'Ciudad de México'), ('Venustiano Carranza', '09', 'Ciudad de México'),
   ('Polanco', '09', 'Ciudad de México'), ('Lomas de Chapultepec', '09', 'Ciudad de México'),
   ('San Miguel Chapultepec', '09', 'Ciudad de México'), ('Roma Norte', '09', 'Ciudad de México'),
   ('Col. Roma Norte', '09', 'Ciudad de México'), ('Portales', '09', 'Ciudad de México'),
   ('Magdalena de las Salinas', '09', 'Ciudad de México'), ('Lindavista', '09', 'Ciudad de México'),
   ('Insurgentes Cuicuilco', '09', 'Ciudad de México'), ('Lomas de Virreyes', '09', 'Ciudad de México'),
   ('Héroes de Padierna', '09', 'Ciudad de México'), ('Col. Coyoacán', '09', 'Ciudad de México'),
   ('Col. Tacuba', '09', 'Ciudad de México'), ('Tacuba', '09', 'Ciudad de México'),
   ('Tlalpan Sección 16', '09', 'Ciudad de México'), ('Coapa', '09', 'Ciudad de México'),
   ('Narvarte', '09', 'Ciudad de México'), ('Doctores', '09', 'Ciudad de México'),
   -- Estado de México
   ('Toluca', '15', 'Toluca'), ('Toluca de Lerdo', '15', 'Toluca'), ('Metepec', '15', 'Metepec'),
   ('Tlalnepantla', '15', 'Tlalnepantla'), ('Tlalnepantla de Baz', '15', 'Tlalnepantla'),
   ('San Lucas Tepetlacalco', '15', 'Tlalnepantla'), ('Tepetlacalco', '15', 'Tlalnepantla'),
   ('Naucalpan', '15', 'Naucalpan'), ('Naucalpan de Juárez', '15', 'Naucalpan'),
   ('Ciudad Satélite', '15', 'Naucalpan'), ('Satélite', '15', 'Naucalpan'),
   ('Lomas Verdes', '15', 'Naucalpan'), ('Huixquilucan', '15', 'Huixquilucan'),
   ('Huixquilucan de Degollado', '15', 'Huixquilucan'), ('Cuautitlán Izcalli', '15', 'Cuautitlán Izcalli'),
   ('Cuautitlán', '15', 'Cuautitlán'), ('Ecatepec', '15', 'Ecatepec'),
   ('Ecatepec de Morelos', '15', 'Ecatepec'), ('Nezahualcóyotl', '15', 'Nezahualcóyotl'),
   ('Ciudad Nezahualcóyotl', '15', 'Nezahualcóyotl'), ('Ixtapaluca', '15', 'Ixtapaluca'),
   ('Ciudad de Ixtapaluca', '15', 'Ixtapaluca'), ('Ocoyoacac', '15', 'Ocoyoacac'),
   ('Atizapán', '15', 'Atizapán de Zaragoza'), ('Atizapán de Zaragoza', '15', 'Atizapán de Zaragoza'),
   ('Ciudad López Mateos', '15', 'Atizapán de Zaragoza'), ('Texcoco', '15', 'Texcoco'),
   ('Zumpango', '15', 'Zumpango'), ('Valle de Chalco', '15', 'Valle de Chalco'),
   ('Chalco', '15', 'Chalco'), ('Amecameca', '15', 'Amecameca'),
   ('Amecameca de Juárez', '15', 'Amecameca'), ('San Mateo Atenco', '15', 'San Mateo Atenco'),
   ('Zinacantepec', '15', 'Zinacantepec'), ('Tultitlán', '15', 'Tultitlán'),
   ('Coacalco', '15', 'Coacalco'), ('Tecámac', '15', 'Tecámac'), ('Lerma', '15', 'Lerma'),
   -- Nuevo León
   ('Monterrey', '19', 'Monterrey'), ('Obispado', '19', 'Monterrey'), ('Cumbres', '19', 'Monterrey'),
   ('San Pedro Garza García', '19', 'San Pedro Garza García'), ('Garza García', '19', 'San Pedro Garza García'),
   ('San Pedro G.G.', '19', 'San Pedro Garza García'),
   ('San Nicolás de los Garza', '19', 'San Nicolás de los Garza'), ('San Nicolás', '19', 'San Nicolás de los Garza'),
   ('General Escobedo', '19', 'General Escobedo'), ('Escobedo', '19', 'General Escobedo'),
   ('Apodaca', '19', 'Apodaca'), ('Santa Catarina', '19', 'Santa Catarina'),
   ('Montemorelos', '19', 'Montemorelos'), ('Linares', '19', 'Linares'),
   -- Jalisco
   ('Guadalajara', '14', 'Guadalajara'), ('Lomas de Guevara', '14', 'Guadalajara'),
   ('Zapopan', '14', 'Zapopan'), ('Tlaquepaque', '14', 'Tlaquepaque'),
   ('San Pedro Tlaquepaque', '14', 'Tlaquepaque'), ('Tonalá', '14', 'Tonalá'),
   ('Tlajomulco de Zúñiga', '14', 'Tlajomulco de Zúñiga'), ('Puerto Vallarta', '14', 'Puerto Vallarta'),
   ('Marina Vallarta', '14', 'Puerto Vallarta'), ('Ajijic', '14', 'Ajijic'), ('Chapala', '14', 'Chapala'),
   ('Ciudad Guzmán', '14', 'Ciudad Guzmán'), ('Zapotlán el Grande', '14', 'Ciudad Guzmán'),
   ('El Salto', '14', 'El Salto'), ('Tepatitlán', '14', 'Tepatitlán'),
   ('Lagos de Moreno', '14', 'Lagos de Moreno'), ('Ocotlán', '14', 'Ocotlán'),
   -- Resto del país (por entidad)
   ('Jesús María', '01', 'Jesús María'), ('Calvillo', '01', 'Calvillo'),
   ('Tijuana', '02', 'Tijuana'), ('Ciudad de Tijuana', '02', 'Tijuana'), ('Zona Río', '02', 'Tijuana'),
   ('Mexicali', '02', 'Mexicali'), ('Ensenada', '02', 'Ensenada'), ('Tecate', '02', 'Tecate'),
   ('Rosarito', '02', 'Rosarito'), ('Playas de Rosarito', '02', 'Rosarito'),
   ('La Paz', '03', 'La Paz'), ('Cabo San Lucas', '03', 'Los Cabos'), ('San José del Cabo', '03', 'Los Cabos'),
   ('Los Cabos', '03', 'Los Cabos'), ('Ciudad del Carmen', '04', 'Ciudad del Carmen'),
   ('Saltillo', '05', 'Saltillo'), ('Torreón', '05', 'Torreón'), ('Monclova', '05', 'Monclova'),
   ('Piedras Negras', '05', 'Piedras Negras'), ('Sabinas', '05', 'Sabinas'),
   ('Ciudad Acuña', '05', 'Ciudad Acuña'), ('Ramos Arizpe', '05', 'Ramos Arizpe'),
   ('Villa de Álvarez', '06', 'Villa de Álvarez'), ('Ciudad de Villa de Álvarez', '06', 'Villa de Álvarez'),
   ('Manzanillo', '06', 'Manzanillo'), ('Tecomán', '06', 'Tecomán'),
   ('Tuxtla Gutiérrez', '07', 'Tuxtla Gutiérrez'), ('Tapachula', '07', 'Tapachula'),
   ('San Cristóbal de las Casas', '07', 'San Cristóbal de las Casas'), ('Comitán', '07', 'Comitán'),
   ('Chihuahua City', '08', 'Chihuahua'), ('Ciudad Juárez', '08', 'Ciudad Juárez'),
   ('Cd. Juárez', '08', 'Ciudad Juárez'), ('Delicias', '08', 'Delicias'),
   ('Hidalgo del Parral', '08', 'Hidalgo del Parral'),
   ('Gómez Palacio', '10', 'Gómez Palacio'), ('Lerdo', '10', 'Lerdo'),
   ('Guanajuato City', '11', 'Guanajuato'), ('León', '11', 'León'), ('León de los Aldama', '11', 'León'),
   ('Irapuato', '11', 'Irapuato'), ('Celaya', '11', 'Celaya'), ('Salamanca', '11', 'Salamanca'),
   ('San Miguel de Allende', '11', 'San Miguel de Allende'), ('Silao', '11', 'Silao'),
   ('Dolores Hidalgo', '11', 'Dolores Hidalgo'),
   ('Acapulco', '12', 'Acapulco'), ('Acapulco de Juárez', '12', 'Acapulco'),
   ('Chilpancingo', '12', 'Chilpancingo'), ('Chilpancingo de los Bravo', '12', 'Chilpancingo'),
   ('Iguala', '12', 'Iguala'), ('Iguala de la Independencia', '12', 'Iguala'),
   ('Zihuatanejo', '12', 'Zihuatanejo'), ('Taxco', '12', 'Taxco'),
   ('Pachuca', '13', 'Pachuca'), ('Pachuca de Soto', '13', 'Pachuca'), ('Actopan', '13', 'Actopan'),
   ('Tulancingo', '13', 'Tulancingo'), ('Tula de Allende', '13', 'Tula de Allende'),
   ('Mineral de la Reforma', '13', 'Mineral de la Reforma'),
   ('Morelia', '16', 'Morelia'), ('Uruapan', '16', 'Uruapan'), ('Zamora', '16', 'Zamora'),
   ('Lázaro Cárdenas', '16', 'Lázaro Cárdenas'),
   ('Cuernavaca', '17', 'Cuernavaca'), ('Cuautla', '17', 'Cuautla'), ('Jiutepec', '17', 'Jiutepec'),
   ('Temixco', '17', 'Temixco'), ('Jojutla', '17', 'Jojutla'), ('Xochitepec', '17', 'Xochitepec'),
   ('Yautepec', '17', 'Yautepec'), ('Emiliano Zapata', '17', 'Emiliano Zapata'),
   ('Tlaltizapán', '17', 'Tlaltizapán'),
   ('Tepic', '18', 'Tepic'), ('Bahía de Banderas', '18', 'Bahía de Banderas'),
   ('Oaxaca City', '20', 'Oaxaca'), ('Oaxaca de Juárez', '20', 'Oaxaca'),
   ('Juchitán', '20', 'Juchitán de Zaragoza'), ('Juchitán de Zaragoza', '20', 'Juchitán de Zaragoza'),
   ('Salina Cruz', '20', 'Salina Cruz'), ('Tuxtepec', '20', 'Tuxtepec'),
   ('Huajuapan de León', '20', 'Huajuapan de León'), ('Ciudad de Huajuapan de León', '20', 'Huajuapan de León'),
   ('Puerto Escondido', '20', 'Puerto Escondido'), ('Tlacolula', '20', 'Tlacolula'),
   ('Miahuatlán de Porfirio Díaz', '20', 'Miahuatlán de Porfirio Díaz'),
   ('Puebla City', '21', 'Puebla'), ('Heroica Puebla de Zaragoza', '21', 'Puebla'),
   ('Cholula', '21', 'Cholula'), ('San Andrés Cholula', '21', 'Cholula'), ('San Pedro Cholula', '21', 'Cholula'),
   ('Tehuacán', '21', 'Tehuacán'), ('Atlixco', '21', 'Atlixco'),
   ('Querétaro City', '22', 'Querétaro'), ('Santiago de Querétaro', '22', 'Querétaro'),
   ('Juriquilla', '22', 'Querétaro'), ('San Juan del Río', '22', 'San Juan del Río'),
   ('El Marqués', '22', 'El Marqués'), ('Corregidora', '22', 'Corregidora'),
   ('Tequisquiapan', '22', 'Tequisquiapan'),
   ('Cancún', '23', 'Cancún'), ('Chetumal', '23', 'Chetumal'), ('Playa del Carmen', '23', 'Playa del Carmen'),
   ('Cozumel', '23', 'Cozumel'), ('San Miguel de Cozumel', '23', 'Cozumel'), ('Tulum', '23', 'Tulum'),
   ('San Luis Potosí City', '24', 'San Luis Potosí'), ('San Luis de Potosí', '24', 'San Luis Potosí'),
   ('Ciudad Valles', '24', 'Ciudad Valles'), ('Soledad de Graciano Sánchez', '24', 'Soledad de Graciano Sánchez'),
   ('Matehuala', '24', 'Matehuala'), ('Rioverde', '24', 'Rioverde'),
   ('Mexquitic de Carmona', '24', 'Mexquitic de Carmona'),
   ('Culiacán', '25', 'Culiacán'), ('Culiacán de Rosales', '25', 'Culiacán'),
   ('Culiacán Rosales', '25', 'Culiacán'), ('Mazatlán', '25', 'Mazatlán'),
   ('Los Mochis', '25', 'Los Mochis'), ('Guasave', '25', 'Guasave'),
   ('Hermosillo', '26', 'Hermosillo'), ('Ciudad Obregón', '26', 'Ciudad Obregón'),
   ('Cd. Obregón', '26', 'Ciudad Obregón'), ('Obregón', '26', 'Ciudad Obregón'),
   ('Nogales', '26', 'Nogales'), ('Guaymas', '26', 'Guaymas'), ('Navojoa', '26', 'Navojoa'),
   ('San Luis Río Colorado', '26', 'San Luis Río Colorado'),
   ('Villahermosa', '27', 'Villahermosa'),
   ('Tampico', '28', 'Tampico'), ('Ciudad Madero', '28', 'Ciudad Madero'), ('Cd. Madero', '28', 'Ciudad Madero'),
   ('Madero', '28', 'Ciudad Madero'), ('Ciudad Victoria', '28', 'Ciudad Victoria'),
   ('Reynosa', '28', 'Reynosa'), ('Matamoros', '28', 'Matamoros'), ('Nuevo Laredo', '28', 'Nuevo Laredo'),
   ('Altamira', '28', 'Altamira'), ('Ciudad Mante', '28', 'Ciudad Mante'),
   ('Tlaxcala City', '29', 'Tlaxcala'), ('Apizaco', '29', 'Apizaco'), ('Calpulalpan', '29', 'Calpulalpan'),
   ('Santa Ana Chiautempan', '29', 'Chiautempan'), ('Huamantla', '29', 'Huamantla'),
   ('Puerto de Veracruz', '30', 'Veracruz'), ('Veracruz Puerto', '30', 'Veracruz'),
   ('Xalapa', '30', 'Xalapa'), ('Jalapa', '30', 'Xalapa'), ('Xalapa-Enríquez', '30', 'Xalapa'),
   ('Boca del Río', '30', 'Boca del Río'), ('Córdoba', '30', 'Córdoba'), ('Orizaba', '30', 'Orizaba'),
   ('Coatzacoalcos', '30', 'Coatzacoalcos'), ('Minatitlán', '30', 'Minatitlán'),
   ('Poza Rica', '30', 'Poza Rica'), ('Poza Rica de Hidalgo', '30', 'Poza Rica'),
   ('Tuxpan', '30', 'Tuxpan'), ('Tempoal', '30', 'Tempoal'),
   ('Mérida', '31', 'Mérida'), ('Valladolid', '31', 'Valladolid'), ('Tizimín', '31', 'Tizimín'),
   ('Progreso', '31', 'Progreso'),
   ('Zacatecas City', '32', 'Zacatecas'), ('Fresnillo', '32', 'Fresnillo'),
   ('Potosí', '24', 'San Luis Potosí')
  ) AS v (a, c, ciudad)
ON CONFLICT (k) DO NOTHING;

-- 3d. "<Ciudad> Centro" (barrio céntrico: "Torreón Centro", "Saltillo Centro").
INSERT INTO staging.ref_lugar (alias, k, clave, ciudad, tipo)
SELECT ciudad || ' Centro', staging.fn_clave(ciudad || ' Centro'), clave, ciudad, 'C'
  FROM (SELECT DISTINCT ON (ciudad) ciudad, clave FROM staging.ref_lugar
         WHERE tipo IN ('C', 'A') AND ciudad IS NOT NULL ORDER BY ciudad, clave) c
ON CONFLICT (k) DO NOTHING;

-- ---------------------------------------------------------------------
-- 4. Reglas por expresión regular para familias de variantes que no se
--    pueden enumerar (se aplican sobre la forma normalizada fn_clave).
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.ref_regla_geo CASCADE;
CREATE TABLE staging.ref_regla_geo (
    orden       smallint PRIMARY KEY,
    patron      text     NOT NULL,
    clave       char(2)  NOT NULL REFERENCES staging.ref_entidad (clave),
    ciudad      text,
    tipo        char(1)  NOT NULL CHECK (tipo IN ('E', 'C', 'A')),
    descripcion text     NOT NULL
);

INSERT INTO staging.ref_regla_geo VALUES
 (1,  '^(del|deleg|delegacion|delagacion|alc|alcaldia) (tlalpan|tialpan|coyoacan|cuauhtemoc|cuahutemoc|cuahtemoc|cuautemoc|benito juarez|miguel hidalgo|azcapotzalco|iztapalapa|iztacalco|gustavo a madero|gustavo adolfo madero|alvaro obregon|cuajimalpa|magdalena contreras|milpa alta|tlahuac|xochimilco|venustiano carranza)',
      '09', 'Ciudad de México', 'C', 'Alcaldía de la CDMX con prefijo (Del., Alc., Delegación)'),
 (2,  '^m[a-z]{0,2}x[a-z]{0,4} c[a-z]{0,3}y( |$)', '09', 'Ciudad de México', 'C', 'Mexico City y errores de dedo (Mex Ctity, Miexico City)'),
 (3,  '^(ciudad|cuidad|cd)( de)? m[ea]?x', '09', 'Ciudad de México', 'C', 'Ciudad de México / Cd. México y errores de dedo'),
 (4,  '(^| )cdmx( |$)', '09', 'Ciudad de México', 'C', 'CDMX dentro del texto'),
 (5,  '^((mexico|mex|cd|ciudad( de)?) )?(city )?(d ?f|dif|dfe|fd)( .*)?$', '09', NULL, 'E', 'D.F., DF, México D.F. y variantes'),
 (6,  '(^| )(distr|distic|federal|fededral|federeal|dismexicotrito)', '09', NULL, 'E', 'Distrito Federal / Federal District y errores de dedo'),
 (7,  '^(estado|edo|est|estand|state)( (de|do|of))? m[ea]?x', '15', NULL, 'E', 'Estado de México / Edo. Méx. / State of Mexico'),
 (8,  '^(mx )?(e ?mex|edomex)( |$)', '15', NULL, 'E', 'EMEX / Edomex'),
 (9,  '^(nuevo|neuvo|nueo|new) ?le', '19', NULL, 'E', 'Nuevo León y errores de dedo'),
 (10, '^(mx )?n ?le?( |$)', '19', NULL, 'E', 'N.L. / NL / NLE'),
 (11, '^(mx )?jal(isco)?( |$)', '14', NULL, 'E', 'Jal. / Jalisco (con sufijos)'),
 (12, '^s ?l ?p( |$)', '24', 'San Luis Potosí', 'A', 'S.L.P. / SLP'),
 (13, '^san (luis|lis|lusi) (de )?p', '24', 'San Luis Potosí', 'A', 'San Luis Potosí y errores de dedo'),
 (14, '^baja calif.* sur|^b ?c ?s( |$)', '03', NULL, 'E', 'Baja California Sur / B.C.S.'),
 (15, '^baja calif|^b ?c( |$)', '02', NULL, 'E', 'Baja California (Norte) / B.C.');

-- ---------------------------------------------------------------------
-- 5. Funciones de clasificación de componentes
-- ---------------------------------------------------------------------

-- Texto genérico que no identifica lugar ni institución
-- ("Many Locations", "Local Institution", "For additional information...").
CREATE OR REPLACE FUNCTION staging.fn_es_generico(k text)
RETURNS boolean
LANGUAGE sql IMMUTABLE AS $$
    SELECT k IS NULL
        OR k ~ '(many|multiple|mutiple) (locations|cities|sites|facilities)|^multiple facilities|cities in mexico|local institution|not provided|^missing$|dummy value|choose any state|please select|predeterminado|none non us|outside u s|ni ee uu|for recruiting locations|for additional information|call the clinical trials|contact the clinical trials|eastern time|utc gmt|mon fri|monday friday|ctlilly|speak with your|personal physician|^[0-9]+ locations$|call 1 option|not aplicable|not applicable|generic institution|^(mexico|mx|mex|mexico mexico|mexico de mexico|mexico cp|cp|c p|est|all|ciudad|ciudad de|delegacion|deleg|codigo)$|^[0-9 ]+$';
$$;

-- ¿El componente parece nombre de institución (hospital, clínica, sitio)?
CREATE OR REPLACE FUNCTION staging.fn_parece_institucion(k text)
RETURNS boolean
LANGUAGE sql IMMUTABLE AS $$
    SELECT k ~ ('(hospital|hosp |clinic|centro|center|centre|instituto|institute|institucion|site|investiga|research|universi|unidad|unit |consult|medic|fundacion|foundation|asociacion|association|grupo|group|oncolog|cardio|salud|health|pharma|farma|study|trial|office|imss|issste|isste|derma|reuma|speak|physician|contact|ctlilly|private|privad|practice|smo|cancer|neuro|endocrin|obesidad|diabet|metabol|gastro|pediatr|nutricion|biomed|laborator|hemato|oftalm|ophthal|vision|retina|cirug|surgery|sanatorio|dispensario|departament|department|servicio|service|torre|piso|suite|edificio|building|umae|siglo xxi|la raza|angeles|christus|tecnologico|itesm|unam|uanl|ipn|sociedad|operadora|^dr |^dra |^h |^hg |^c s |^c e |(^| )(s c|sc|s a|sa|a c|ac|i a p|iap|s c p|sapi|s de r l|cv|c v)( |$)'
           -- fragmentos de domicilio (no son ciudad): Av., Int., Calle, No., Col., Fracc.
           || '|(^| )(av|avenida|calle|int|interior|no|num|numero|local|col|colonia|fracc|fraccionamiento|blvd|boulevard|esq|esquina|manzana|mz|lote|km|carretera|calzada|calz|prolongacion|prol|planta|baja|ala)( |$))');
$$;

-- Normaliza un código postal mexicano a 5 dígitos (sin validar el prefijo).
--   5 dígitos -> igual;  4 dígitos -> se antepone el 0 perdido (CDMX);
--   6 dígitos que empiezan con 0 -> se quita ese 0;  otro -> NULL.
-- Es una sola expresión IMMUTABLE sin FROM, así PostgreSQL la "inlinea"
-- dentro de cada consulta en lugar de planearla en cada llamada.
CREATE OR REPLACE FUNCTION staging.fn_cp_normalizar(x text)
RETURNS text
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE length(regexp_replace(coalesce(x, ''), '\D', '', 'g'))
             WHEN 5 THEN regexp_replace(coalesce(x, ''), '\D', '', 'g')
             WHEN 4 THEN '0' || regexp_replace(coalesce(x, ''), '\D', '', 'g')
             WHEN 6 THEN CASE WHEN left(regexp_replace(coalesce(x, ''), '\D', '', 'g'), 1) = '0'
                              THEN right(regexp_replace(coalesce(x, ''), '\D', '', 'g'), 5) END
           END;
$$;

-- Igual que la anterior, pero devuelve NULL si el prefijo no existe en SEPOMEX.
-- (Para consultas puntuales; en procesos masivos conviene un JOIN con
-- staging.ref_cp_prefijo, como hace 04_sedes.sql.)
CREATE OR REPLACE FUNCTION staging.fn_cp_mx(x text)
RETURNS char(5)
LANGUAGE sql STABLE AS $$
    SELECT staging.fn_cp_normalizar(x)::char(5)
     WHERE EXISTS (SELECT 1 FROM staging.ref_cp_prefijo p
                    WHERE p.prefijo = left(staging.fn_cp_normalizar(x), 2));
$$;

-- Busca el mejor lugar para un componente normalizado p_k (salida de fn_clave).
-- Prioridad: regla > coincidencia exacta > prefijo/sufijo de 1-3 palabras
--            > coincidencia aproximada (distancia de Levenshtein).
DROP FUNCTION IF EXISTS staging.fn_buscar_lugar(text);
CREATE FUNCTION staging.fn_buscar_lugar(p_k text)
RETURNS TABLE (clave char(2), ciudad text, tipo char(1), metodo text, distancia int)
LANGUAGE sql STABLE AS $$
    WITH palabras AS (SELECT string_to_array(p_k, ' ') AS w),
         partes AS (   -- prefijos (p) y sufijos (s) de 1 a 3 palabras
            SELECT array_to_string(w[1:i], ' ') AS v, 0 AS es_sufijo, i AS n
              FROM palabras, generate_series(1, least(3, cardinality(w) - 1)) i
            UNION ALL
            SELECT array_to_string(w[cardinality(w) - i + 1:cardinality(w)], ' '), 1, i
              FROM palabras, generate_series(1, least(3, cardinality(w) - 1)) i
         ),
         candidatos AS (
            SELECT r.clave, r.ciudad, r.tipo, 'regla'::text AS metodo, 0 AS distancia, 1 AS prio, r.orden AS sub
              FROM staging.ref_regla_geo r WHERE p_k ~ r.patron
            UNION ALL
            SELECT l.clave, l.ciudad, l.tipo, 'exacto', 0, 2, 0
              FROM staging.ref_lugar l WHERE l.k = p_k
            UNION ALL
            -- en un componente "Ciudad Estado" se prefiere la ciudad (C/A),
            -- luego el prefijo sobre el sufijo y luego la parte más larga
            SELECT l.clave, l.ciudad, l.tipo, 'parcial', 0, 3,
                   (CASE l.tipo WHEN 'C' THEN 0 WHEN 'A' THEN 1 ELSE 2 END) * 100
                   + p.es_sufijo * 10 - p.n
              FROM staging.ref_lugar l JOIN partes p ON l.k = p.v
            UNION ALL
            SELECT l.clave, l.ciudad, l.tipo, 'aproximado', levenshtein(p_k, l.k), 4, levenshtein(p_k, l.k)
              FROM staging.ref_lugar l
             WHERE length(p_k) >= 6 AND length(l.k) >= 6
               AND levenshtein(p_k, l.k) <= CASE WHEN length(l.k) >= 8 THEN 2 ELSE 1 END
         )
    SELECT clave, ciudad, tipo, metodo, distancia
      FROM candidatos
     ORDER BY prio, sub
     LIMIT 1;
$$;
