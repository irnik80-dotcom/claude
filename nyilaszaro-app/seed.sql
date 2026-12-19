-- Minta törzsadatok: így látszik, hogyan működik a rugalmas attribútum-rendszer.
-- (Futtatás a schema.sql után.)

INSERT INTO vat_rates (name, rate, is_default) VALUES
  ('27%', 27, true), ('5%', 5, false), ('Fordított ÁFA', 0, false);

INSERT INTO product_categories (code, name, sort_order) VALUES
  ('window',  'Ablak', 1),
  ('door',    'Ajtó', 2),
  ('gate',    'Kapu', 3),
  ('shading', 'Árnyékolás', 4),
  ('motor',   'Motor és vezérlés', 5),
  ('service', 'Szolgáltatás', 6);

INSERT INTO product_types (category_id, code, name, pricing_unit, is_motorizable)
SELECT id, v.code, v.name, v.unit, v.motor
FROM product_categories c
JOIN (VALUES
  ('window','pvc_window','Műanyag ablak','m2',false),
  ('window','alu_window','Alumínium ablak','m2',false),
  ('door','entrance_door','Bejárati ajtó','piece',false),
  ('door','balcony_door','Erkélyajtó / tolóajtó','m2',false),
  ('gate','sectional_gate','Szekcionált garázskapu','piece',true),
  ('gate','sliding_gate','Tolókapu','piece',true),
  ('gate','swing_gate','Szárnyas kapu','piece',true),
  ('shading','ext_blind','Külső zsaluzia','m2',true),
  ('shading','roller_shutter','Redőny','m2',true),
  ('shading','awning','Napellenző','m2',true),
  ('shading','insect_screen','Szúnyogháló','m2',false),
  ('motor','gate_motor','Kapumotor','piece',false),
  ('motor','remote','Távirányító / vezérlés','piece',false),
  ('service','installation','Beépítés','lump',false),
  ('service','delivery','Szállítás','lump',false)
) AS v(cat, code, name, unit, motor) ON c.code = v.cat;

-- Ablak attribútumai
INSERT INTO attribute_definitions
  (product_type_id, key, label, data_type, unit, is_required, affects_price, voice_aliases, sort_order)
SELECT t.id, v.key, v.label, v.data_type, v.unit, v.req, v.price, v.aliases, v.ord
FROM product_types t
JOIN (VALUES
  ('width_mm','Szélesség','number','mm',true,true,ARRAY['szélesség','széles'],1),
  ('height_mm','Magasság','number','mm',true,true,ARRAY['magasság','magas'],2),
  ('opening','Nyitásmód','choice',NULL,true,true,ARRAY['nyitás'],3),
  ('color','Szín','choice',NULL,true,true,ARRAY['szín'],4),
  ('glazing','Üvegezés','choice',NULL,false,true,ARRAY['üveg'],5),
  ('sill','Párkány','boolean',NULL,false,true,ARRAY['párkány'],6)
) AS v(key,label,data_type,unit,req,price,aliases,ord) ON t.code = 'pvc_window';

INSERT INTO attribute_options (attribute_id, value, label, voice_aliases, sort_order)
SELECT a.id, v.value, v.label, v.aliases, v.ord
FROM attribute_definitions a
JOIN product_types t ON t.id = a.product_type_id AND t.code = 'pvc_window'
JOIN (VALUES
  ('opening','fixed','Fix',ARRAY['fix','nem nyíló'],1),
  ('opening','tilt_turn','Bukó-nyíló',ARRAY['bukó nyíló','bukónyíló'],2),
  ('opening','turn','Nyíló',ARRAY['nyíló'],3),
  ('color','white','Fehér',ARRAY['fehér'],1),
  ('color','anthracite','Antracit',ARRAY['antracit','szürke'],2),
  ('color','golden_oak','Aranytölgy',ARRAY['aranytölgy'],3),
  ('glazing','double','2 rétegű',ARRAY['kétrétegű','dupla'],1),
  ('glazing','triple','3 rétegű',ARRAY['háromrétegű','tripla'],2)
) AS v(attr,value,label,aliases,ord) ON a.key = v.attr;

-- Szekcionált kapu attribútumai
INSERT INTO attribute_definitions
  (product_type_id, key, label, data_type, unit, is_required, affects_price, voice_aliases, sort_order)
SELECT t.id, v.key, v.label, v.data_type, v.unit, v.req, v.price, v.aliases, v.ord
FROM product_types t
JOIN (VALUES
  ('width_mm','Nyílásszélesség','number','mm',true,true,ARRAY['szélesség'],1),
  ('height_mm','Nyílásmagasság','number','mm',true,true,ARRAY['magasság'],2),
  ('lintel_mm','Áthidaló alatti hely','number','mm',true,false,ARRAY['áthidaló'],3),
  ('side_left_mm','Bal oldalfal','number','mm',true,false,ARRAY['bal oldal'],4),
  ('side_right_mm','Jobb oldalfal','number','mm',true,false,ARRAY['jobb oldal'],5),
  ('depth_mm','Beállási mélység','number','mm',true,false,ARRAY['mélység'],6),
  ('panel','Lemezminta','choice',NULL,false,true,ARRAY['minta'],7),
  ('color','Szín','choice',NULL,true,true,ARRAY['szín'],8)
) AS v(key,label,data_type,unit,req,price,aliases,ord) ON t.code = 'sectional_gate';

-- Egy minta ügyfél és felmérés, hogy lássuk a jsonb tételeket
INSERT INTO customers (name, phone, email, source) VALUES
  ('Minta Ügyfél', '+36 30 123 4567', 'minta@example.com', 'ajánlás');
INSERT INTO sites (customer_id, city, street, postal_code)
  SELECT id, 'Debrecen', 'Minta utca 1.', '4025' FROM customers;
INSERT INTO projects (customer_id, site_id, title, status, number)
  SELECT c.id, s.id, 'Ablakcsere + garázskapu', 'surveyed', 'P-2026-0001'
  FROM customers c JOIN sites s ON s.customer_id = c.id;
INSERT INTO surveys (project_id, status) SELECT id, 'completed' FROM projects;
INSERT INTO openings (survey_id, label, floor)
  SELECT id, 'Nappali bal ablak', 'földszint' FROM surveys;
INSERT INTO survey_items (survey_id, opening_id, product_type_id, attributes, input_method, voice_transcript)
  SELECT s.id, o.id, t.id,
         '{"width_mm":1200,"height_mm":1500,"opening":"tilt_turn","color":"white","glazing":"triple"}'::jsonb,
         'voice', 'ablak százhúsz szer százötven bukó nyíló fehér háromrétegű'
  FROM surveys s JOIN openings o ON o.survey_id = s.id
  JOIN product_types t ON t.code = 'pvc_window';
