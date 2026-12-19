-- =====================================================================
-- Nyílászáró- és kapuvállalkozás adatmodellje (PostgreSQL 14+)
-- Ablak, ajtó, kapu, zsaluzia/árnyékolás, motorizálás, gyártói
-- ajánlatkérés, ügyfélajánlat, megrendelés, beépítés, szerviz.
--
-- Konvenciók:
--  * Minden azonosító UUID: az Android app offline is tud rekordot
--    létrehozni, és később ütközés nélkül szinkronizál.
--  * created_at / updated_at / deleted_at (soft delete) a szinkronhoz.
--  * Pénz: numeric(14,2). Százalék: numeric(5,2).
--  * A termékek eltérő adatait nem külön táblák, hanem "attribútum-
--    definíciók" + jsonb értékek tárolják (lásd 3. blokk).
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;   -- gen_random_uuid()
CREATE EXTENSION IF NOT EXISTS citext;     -- kis-nagybetű független e-mail

-- ---------------------------------------------------------------------
-- 0. Közös segédek
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END $$ LANGUAGE plpgsql;

-- Számlálók az olvasható sorszámokhoz (pl. AJ-2026-0042)
CREATE TABLE number_sequences (
  key          text PRIMARY KEY,           -- 'quote', 'project', 'rfq', 'order'
  prefix       text NOT NULL,
  year         int  NOT NULL,
  last_value   int  NOT NULL DEFAULT 0
);

-- ---------------------------------------------------------------------
-- 1. Felhasználók és jogosultság
-- ---------------------------------------------------------------------
CREATE TABLE users (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email         citext NOT NULL UNIQUE,
  password_hash text,
  full_name     text NOT NULL,
  phone         text,
  role          text NOT NULL CHECK (role IN
                  ('admin','office','surveyor','installer','accountant')),
  -- A szerelő ne lássa az árakat: ezt a jogosultság-réteg kezeli
  can_see_prices boolean NOT NULL DEFAULT false,
  is_active     boolean NOT NULL DEFAULT true,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  deleted_at    timestamptz
);

CREATE TABLE devices (               -- Android készülékek / push token
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      uuid NOT NULL REFERENCES users(id),
  push_token   text,
  platform     text NOT NULL DEFAULT 'android',
  last_sync_at timestamptz,
  created_at   timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------
-- 2. Ügyfelek, helyszínek, ügyletek (projektek)
-- ---------------------------------------------------------------------
CREATE TABLE customers (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  type          text NOT NULL DEFAULT 'person' CHECK (type IN ('person','company')),
  name          text NOT NULL,
  tax_number    text,
  billing_address text,
  email         citext,
  phone         text,
  source        text,                       -- honnan jött: Facebook, ajánlás, web...
  marketing_consent boolean NOT NULL DEFAULT false,   -- GDPR
  notes         text,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  deleted_at    timestamptz
);

CREATE TABLE customer_contacts (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id  uuid NOT NULL REFERENCES customers(id),
  name         text NOT NULL,
  role         text,                        -- pl. építésvezető, házastárs
  email        citext,
  phone        text,
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now(),
  deleted_at   timestamptz
);

-- Egy ügyfélnek több helyszíne (cím) lehet
CREATE TABLE sites (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id  uuid NOT NULL REFERENCES customers(id),
  label        text,                        -- pl. "Nyaraló", "Telephely"
  postal_code  text,
  city         text,
  street       text,
  lat          numeric(9,6),
  lon          numeric(9,6),
  access_notes text,                        -- kapukód, kutya, parkolás
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now(),
  deleted_at   timestamptz
);

-- Az "ügylet" a központi fonal: érdeklődéstől a lezárásig
CREATE TABLE projects (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  number        text UNIQUE,                -- pl. P-2026-0042
  customer_id   uuid NOT NULL REFERENCES customers(id),
  site_id       uuid REFERENCES sites(id),
  title         text NOT NULL,
  status        text NOT NULL DEFAULT 'inquiry' CHECK (status IN (
                  'inquiry','survey_planned','surveyed','supplier_rfq',
                  'quoted','accepted','ordered','in_production','delivered',
                  'installing','installed','invoiced','closed','lost')),
  lost_reason   text,
  owner_id      uuid REFERENCES users(id),  -- felelős kolléga
  next_action_at timestamptz,               -- visszahívás-emlékeztető
  next_action_note text,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  deleted_at    timestamptz
);
CREATE INDEX ON projects (customer_id);
CREATE INDEX ON projects (status);
CREATE INDEX ON projects (next_action_at);

-- Kommunikációs napló / jegyzetek bármihez
CREATE TABLE activities (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id   uuid REFERENCES projects(id),
  customer_id  uuid REFERENCES customers(id),
  user_id      uuid REFERENCES users(id),
  kind         text NOT NULL CHECK (kind IN
                 ('call','email','sms','visit','note','status_change')),
  body         text,
  occurred_at  timestamptz NOT NULL DEFAULT now(),
  created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON activities (project_id, occurred_at DESC);

-- ---------------------------------------------------------------------
-- 3. Termékkatalógus, rugalmas attribútumokkal
--    A "mit mérünk fel és mit árazunk" itt van definiálva.
-- ---------------------------------------------------------------------
CREATE TABLE suppliers (               -- gyártók / beszállítók
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name           text NOT NULL,
  tax_number     text,
  website        text,
  rfq_channel    text NOT NULL DEFAULT 'email'
                   CHECK (rfq_channel IN ('email','portal','excel','phone')),
  rfq_email      citext,
  payment_terms  text,
  default_lead_days int,                  -- jellemző szállítási idő
  notes          text,
  is_active      boolean NOT NULL DEFAULT true,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  deleted_at     timestamptz
);

CREATE TABLE supplier_contacts (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  supplier_id  uuid NOT NULL REFERENCES suppliers(id),
  name         text NOT NULL,
  role         text,
  email        citext,
  phone        text,
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now(),
  deleted_at   timestamptz
);

-- Főcsoportok: ablak, ajtó, kapu, árnyékolás, motor, tartozék, szolgáltatás
CREATE TABLE product_categories (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  parent_id  uuid REFERENCES product_categories(id),
  code       text NOT NULL UNIQUE,
  name       text NOT NULL,
  sort_order int  NOT NULL DEFAULT 0
);

-- Terméktípus = egy felmérhető/árazható dolog sablonja
-- (pl. "Műanyag ablak", "Szekcionált garázskapu", "Külső zsaluzia", "Kapumotor")
CREATE TABLE product_types (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id  uuid NOT NULL REFERENCES product_categories(id),
  code         text NOT NULL UNIQUE,
  name         text NOT NULL,
  -- Árazási mód: m2 alapú, darab, folyóméter, szabad összeg
  pricing_unit text NOT NULL DEFAULT 'piece'
                 CHECK (pricing_unit IN ('piece','m2','lm','lump')),
  is_motorizable boolean NOT NULL DEFAULT false,
  is_service   boolean NOT NULL DEFAULT false,   -- beépítés, szállítás, bontás
  is_active    boolean NOT NULL DEFAULT true,
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now()
);

-- Attribútumdefiníciók: milyen mezőket kell kitölteni a típushoz
-- (szélesség, magasság, nyitásirány, szín, üveg, motor típusa ...)
CREATE TABLE attribute_definitions (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  product_type_id uuid NOT NULL REFERENCES product_types(id),
  key             text NOT NULL,              -- gépi név: width_mm
  label           text NOT NULL,              -- megjelenő: Szélesség
  data_type       text NOT NULL CHECK (data_type IN
                    ('number','text','boolean','choice','multichoice')),
  unit            text,                       -- mm, cm, kg
  is_required     boolean NOT NULL DEFAULT false,
  affects_price   boolean NOT NULL DEFAULT false,
  voice_aliases   text[] NOT NULL DEFAULT '{}', -- diktáláshoz: {'szélesség','széles'}
  min_value       numeric,
  max_value       numeric,
  default_value   jsonb,
  sort_order      int NOT NULL DEFAULT 0,
  UNIQUE (product_type_id, key)
);

CREATE TABLE attribute_options (       -- választható értékek (choice)
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  attribute_id  uuid NOT NULL REFERENCES attribute_definitions(id),
  value         text NOT NULL,              -- gépi: bukó_nyíló
  label         text NOT NULL,              -- megjelenő: Bukó-nyíló
  voice_aliases text[] NOT NULL DEFAULT '{}',
  sort_order    int NOT NULL DEFAULT 0,
  UNIQUE (attribute_id, value)
);

-- Gyártói termékcsalád / modell (pl. "Rehau Synego", "Hörmann LPU 42")
CREATE TABLE products (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  supplier_id     uuid NOT NULL REFERENCES suppliers(id),
  product_type_id uuid NOT NULL REFERENCES product_types(id),
  name            text NOT NULL,
  sku             text,
  description     text,
  warranty_months int,
  is_active       boolean NOT NULL DEFAULT true,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

-- Árlisták (verziózva: az árak változnak)
CREATE TABLE price_lists (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  supplier_id   uuid NOT NULL REFERENCES suppliers(id),
  name          text NOT NULL,
  valid_from    date NOT NULL,
  valid_to      date,
  currency      char(3) NOT NULL DEFAULT 'HUF',
  source_file_id uuid,                      -- feltöltött eredeti (attachments)
  created_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE price_list_items (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  price_list_id  uuid NOT NULL REFERENCES price_lists(id),
  product_id     uuid NOT NULL REFERENCES products(id),
  -- Méretsáv vagy opció, amire az ár érvényes. Rugalmas, jsonb:
  -- {"width_mm":[800,1200],"height_mm":[1000,1500],"color":"antracit"}
  conditions     jsonb NOT NULL DEFAULT '{}',
  unit_price     numeric(14,2) NOT NULL,
  min_price      numeric(14,2)              -- minimális tételár m²-es árnál
);
CREATE INDEX ON price_list_items (price_list_id, product_id);

-- Kapcsolati szabályok (ehhez a kapuhoz ilyen motor illik)
CREATE TABLE product_compatibility (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id     uuid NOT NULL REFERENCES products(id),
  compatible_id  uuid NOT NULL REFERENCES products(id),
  kind           text NOT NULL DEFAULT 'accessory'
                   CHECK (kind IN ('motor','control','accessory','option')),
  UNIQUE (product_id, compatible_id)
);

CREATE TABLE vat_rates (
  id       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name     text NOT NULL,                   -- pl. "27%", "Fordított ÁFA"
  rate     numeric(5,2) NOT NULL,
  is_default boolean NOT NULL DEFAULT false
);

-- ---------------------------------------------------------------------
-- 4. Felmérés (az Android app fő adatai)
-- ---------------------------------------------------------------------
CREATE TABLE surveys (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id    uuid NOT NULL REFERENCES projects(id),
  surveyor_id   uuid REFERENCES users(id),
  surveyed_at   timestamptz,
  status        text NOT NULL DEFAULT 'draft'
                  CHECK (status IN ('draft','completed','revised')),
  notes         text,
  customer_signature_id uuid,                -- attachments
  client_uuid   uuid,                        -- app-oldali azonosító (szinkron)
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  deleted_at    timestamptz
);
CREATE INDEX ON surveys (project_id);

-- Nyílás = fizikai hely a házban ("Nappali bal ablak", "Garázs", "Bejárati kapu")
CREATE TABLE openings (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  survey_id   uuid NOT NULL REFERENCES surveys(id),
  label       text NOT NULL,
  floor       text,                          -- földszint, emelet
  room        text,
  wall_type   text,                          -- tégla, panel, falazat vastagsága
  wall_thickness_mm int,
  measured_width_mm  int,                    -- nyers helyszíni méret
  measured_height_mm int,
  notes       text,
  sort_order  int NOT NULL DEFAULT 0,
  client_uuid uuid,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  deleted_at  timestamptz
);
CREATE INDEX ON openings (survey_id);

-- Felmérési tétel = ami ide kerül (ablak, zsaluzia, motor...). Egy nyíláshoz
-- több is tartozhat: ablak + zsaluzia + szúnyogháló.
CREATE TABLE survey_items (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  survey_id       uuid NOT NULL REFERENCES surveys(id),
  opening_id      uuid REFERENCES openings(id),
  parent_item_id  uuid REFERENCES survey_items(id), -- motor -> kapu, zsaluzia -> ablak
  product_type_id uuid NOT NULL REFERENCES product_types(id),
  quantity        int NOT NULL DEFAULT 1 CHECK (quantity > 0),
  -- A típus attribútumainak értéke: {"width_mm":1200,"height_mm":1500,
  -- "opening":"bukó_nyíló","color":"fehér"}
  attributes      jsonb NOT NULL DEFAULT '{}',
  free_text       text,                      -- ami nem fér a sablonba
  input_method    text NOT NULL DEFAULT 'manual'
                    CHECK (input_method IN ('manual','voice')),
  voice_transcript text,                     -- az eredeti diktált szöveg
  sort_order      int NOT NULL DEFAULT 0,
  client_uuid     uuid,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  deleted_at      timestamptz
);
CREATE INDEX ON survey_items (survey_id);
CREATE INDEX ON survey_items USING gin (attributes);

-- ---------------------------------------------------------------------
-- 5. Gyártói ajánlatkérés (RFQ) és beérkezett gyártói ajánlatok
-- ---------------------------------------------------------------------
CREATE TABLE rfqs (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  number       text UNIQUE,
  project_id   uuid NOT NULL REFERENCES projects(id),
  survey_id    uuid NOT NULL REFERENCES surveys(id),
  title        text,
  due_date     date,                          -- meddig várjuk a választ
  notes        text,
  created_by   uuid REFERENCES users(id),
  created_at   timestamptz NOT NULL DEFAULT now(),
  updated_at   timestamptz NOT NULL DEFAULT now()
);

-- Melyik tételek mennek az ajánlatkérésbe
CREATE TABLE rfq_items (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rfq_id          uuid NOT NULL REFERENCES rfqs(id),
  survey_item_id  uuid NOT NULL REFERENCES survey_items(id),
  UNIQUE (rfq_id, survey_item_id)
);

-- Egy RFQ több gyártónak megy ki, külön állapottal
CREATE TABLE rfq_recipients (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rfq_id        uuid NOT NULL REFERENCES rfqs(id),
  supplier_id   uuid NOT NULL REFERENCES suppliers(id),
  status        text NOT NULL DEFAULT 'draft' CHECK (status IN
                  ('draft','sent','answered','declined','expired')),
  sent_at       timestamptz,
  answered_at   timestamptz,
  sent_document_id uuid,                      -- kiküldött PDF/Excel (attachments)
  UNIQUE (rfq_id, supplier_id)
);

-- Beérkezett gyártói ajánlat (fejléc)
CREATE TABLE supplier_quotes (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rfq_recipient_id uuid NOT NULL REFERENCES rfq_recipients(id),
  supplier_ref    text,                       -- a gyártó saját ajánlatszáma
  quote_date      date,
  valid_until     date,
  lead_time_days  int,                        -- szállítási idő
  delivery_cost   numeric(14,2) NOT NULL DEFAULT 0,
  currency        char(3) NOT NULL DEFAULT 'HUF',
  payment_terms   text,
  total_net       numeric(14,2),
  document_id     uuid,                       -- az eredeti PDF/Excel
  is_selected     boolean NOT NULL DEFAULT false,  -- ezt választottuk
  notes           text,
  entered_by      uuid REFERENCES users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

-- Gyártói ajánlat sorai, a felmérési tételhez rendelve
CREATE TABLE supplier_quote_lines (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  supplier_quote_id uuid NOT NULL REFERENCES supplier_quotes(id),
  survey_item_id   uuid REFERENCES survey_items(id),   -- melyik tételre
  product_id       uuid REFERENCES products(id),
  description      text NOT NULL,
  quantity         numeric(12,3) NOT NULL DEFAULT 1,
  unit_cost        numeric(14,2) NOT NULL,             -- beszerzési ár (nettó)
  line_cost        numeric(14,2) NOT NULL,
  notes            text
);
CREATE INDEX ON supplier_quote_lines (supplier_quote_id);
CREATE INDEX ON supplier_quote_lines (survey_item_id);

-- ---------------------------------------------------------------------
-- 6. Ügyfélajánlat
-- ---------------------------------------------------------------------
CREATE TABLE quotes (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  number        text UNIQUE,                  -- AJ-2026-0042
  project_id    uuid NOT NULL REFERENCES projects(id),
  survey_id     uuid REFERENCES surveys(id),
  version       int  NOT NULL DEFAULT 1,
  parent_quote_id uuid REFERENCES quotes(id), -- módosított verzió előzménye
  status        text NOT NULL DEFAULT 'draft' CHECK (status IN
                  ('draft','sent','viewed','accepted','rejected',
                   'expired','superseded')),
  valid_until   date,
  intro_text    text,
  terms_text    text,                         -- fizetési/garancia feltételek
  discount_percent numeric(5,2) NOT NULL DEFAULT 0,   -- az egész ajánlatra
  total_net     numeric(14,2) NOT NULL DEFAULT 0,
  total_vat     numeric(14,2) NOT NULL DEFAULT 0,
  total_gross   numeric(14,2) NOT NULL DEFAULT 0,
  total_cost    numeric(14,2) NOT NULL DEFAULT 0,     -- belső: beszerzési összeg
  public_token  text UNIQUE,                  -- online megtekintő link
  sent_at       timestamptz,
  accepted_at   timestamptz,
  accepted_by_name text,
  acceptance_signature_id uuid,               -- attachments
  created_by    uuid REFERENCES users(id),
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  deleted_at    timestamptz
);
CREATE INDEX ON quotes (project_id);

-- Alternatívák: "A" (alu) és "B" (műanyag) változat
CREATE TABLE quote_variants (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_id   uuid NOT NULL REFERENCES quotes(id),
  label      text NOT NULL DEFAULT 'A',
  title      text,
  is_chosen  boolean NOT NULL DEFAULT false,
  sort_order int NOT NULL DEFAULT 0
);

CREATE TABLE quote_lines (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_id         uuid NOT NULL REFERENCES quotes(id),
  variant_id       uuid REFERENCES quote_variants(id),
  survey_item_id   uuid REFERENCES survey_items(id),
  supplier_quote_line_id uuid REFERENCES supplier_quote_lines(id),
  line_type        text NOT NULL DEFAULT 'product' CHECK (line_type IN
                     ('product','installation','delivery','demolition',
                      'service','discount','custom')),
  description      text NOT NULL,
  quantity         numeric(12,3) NOT NULL DEFAULT 1,
  unit             text NOT NULL DEFAULT 'db',
  unit_cost        numeric(14,2) NOT NULL DEFAULT 0,   -- beszerzési (belső)
  margin_percent   numeric(5,2) NOT NULL DEFAULT 0,    -- árrés
  discount_percent numeric(5,2) NOT NULL DEFAULT 0,    -- soronkénti kedvezmény
  unit_price_net   numeric(14,2) NOT NULL,             -- ügyfélár nettó
  vat_rate_id      uuid REFERENCES vat_rates(id),
  vat_percent      numeric(5,2) NOT NULL DEFAULT 27,
  line_net         numeric(14,2) NOT NULL,
  line_gross       numeric(14,2) NOT NULL,
  sort_order       int NOT NULL DEFAULT 0
);
CREATE INDEX ON quote_lines (quote_id);

-- Mikor küldtük, nézte meg, fogadta el: események
CREATE TABLE quote_events (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_id   uuid NOT NULL REFERENCES quotes(id),
  kind       text NOT NULL CHECK (kind IN
               ('sent','viewed','accepted','rejected','reminded','downloaded')),
  channel    text,                           -- email, link, kézbesítve
  ip         inet,
  occurred_at timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------
-- 7. Megrendelés a gyártónál, szállítás
-- ---------------------------------------------------------------------
CREATE TABLE supplier_orders (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  number          text UNIQUE,
  project_id      uuid NOT NULL REFERENCES projects(id),
  supplier_id     uuid NOT NULL REFERENCES suppliers(id),
  supplier_quote_id uuid REFERENCES supplier_quotes(id),
  status          text NOT NULL DEFAULT 'draft' CHECK (status IN
                    ('draft','sent','confirmed','in_production','shipped',
                     'delivered','cancelled')),
  ordered_at      timestamptz,
  confirmed_at    timestamptz,
  expected_delivery date,
  delivered_at    timestamptz,
  supplier_order_ref text,                   -- gyártói visszaigazolás száma
  total_net       numeric(14,2),
  notes           text,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE supplier_order_lines (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  supplier_order_id  uuid NOT NULL REFERENCES supplier_orders(id),
  supplier_quote_line_id uuid REFERENCES supplier_quote_lines(id),
  survey_item_id     uuid REFERENCES survey_items(id),
  description        text NOT NULL,
  quantity           numeric(12,3) NOT NULL DEFAULT 1,
  unit_cost          numeric(14,2) NOT NULL,
  received_quantity  numeric(12,3) NOT NULL DEFAULT 0,
  damage_note        text                     -- sérült/hiányos szállítás
);

-- ---------------------------------------------------------------------
-- 8. Számlázás és fizetések
-- ---------------------------------------------------------------------
CREATE TABLE invoices (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id    uuid NOT NULL REFERENCES projects(id),
  quote_id      uuid REFERENCES quotes(id),
  kind          text NOT NULL CHECK (kind IN
                  ('deposit','partial','final','proforma','credit')),
  external_system text,                       -- 'szamlazz.hu', 'billingo'
  external_id   text,                         -- a külső rendszer azonosítója
  invoice_number text,
  issue_date    date,
  due_date      date,
  total_net     numeric(14,2) NOT NULL,
  total_gross   numeric(14,2) NOT NULL,
  status        text NOT NULL DEFAULT 'draft' CHECK (status IN
                  ('draft','issued','paid','overdue','cancelled')),
  document_id   uuid,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE payments (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id   uuid NOT NULL REFERENCES projects(id),
  invoice_id   uuid REFERENCES invoices(id),
  direction    text NOT NULL DEFAULT 'in' CHECK (direction IN ('in','out')),
  method       text CHECK (method IN ('cash','transfer','card','other')),
  amount       numeric(14,2) NOT NULL,
  paid_at      date NOT NULL,
  supplier_order_id uuid REFERENCES supplier_orders(id),  -- kimenő: gyártónak
  note         text,
  created_at   timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------
-- 9. Beépítés, ütemezés, átadás
-- ---------------------------------------------------------------------
CREATE TABLE installation_jobs (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id    uuid NOT NULL REFERENCES projects(id),
  site_id       uuid REFERENCES sites(id),
  scheduled_start timestamptz,
  scheduled_end   timestamptz,
  status        text NOT NULL DEFAULT 'planned' CHECK (status IN
                  ('planned','confirmed','in_progress','done','postponed',
                   'cancelled')),
  customer_notified_at timestamptz,
  instructions  text,                         -- a szerelőnek szóló leírás
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  deleted_at    timestamptz
);
CREATE INDEX ON installation_jobs (scheduled_start);

CREATE TABLE job_assignments (
  job_id   uuid NOT NULL REFERENCES installation_jobs(id),
  user_id  uuid NOT NULL REFERENCES users(id),
  is_lead  boolean NOT NULL DEFAULT false,
  PRIMARY KEY (job_id, user_id)
);

-- Mit kell beépíteni ezen a munkán, és mi lett kész
CREATE TABLE job_items (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  job_id          uuid NOT NULL REFERENCES installation_jobs(id),
  survey_item_id  uuid NOT NULL REFERENCES survey_items(id),
  status          text NOT NULL DEFAULT 'pending' CHECK (status IN
                    ('pending','installed','issue','skipped')),
  installed_at    timestamptz,
  issue_note      text
);

-- Munkajelentés / átadás-átvételi jegyzőkönyv
CREATE TABLE handover_reports (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  job_id         uuid NOT NULL REFERENCES installation_jobs(id),
  completed_by   uuid REFERENCES users(id),
  completed_at   timestamptz,
  deficiencies   text,                        -- hiányosságok
  customer_name  text,
  customer_signature_id uuid,                 -- attachments
  notes          text
);

-- ---------------------------------------------------------------------
-- 10. Beépített termékek, garancia, szerviz
-- ---------------------------------------------------------------------
CREATE TABLE installed_units (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  site_id         uuid NOT NULL REFERENCES sites(id),
  project_id      uuid REFERENCES projects(id),
  survey_item_id  uuid REFERENCES survey_items(id),
  product_id      uuid REFERENCES products(id),
  product_type_id uuid NOT NULL REFERENCES product_types(id),
  serial_number   text,
  description     text,
  installed_on    date,
  warranty_until  date,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON installed_units (site_id);
CREATE INDEX ON installed_units (warranty_until);

CREATE TABLE service_tickets (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id     uuid NOT NULL REFERENCES customers(id),
  site_id         uuid REFERENCES sites(id),
  installed_unit_id uuid REFERENCES installed_units(id),
  kind            text NOT NULL DEFAULT 'repair' CHECK (kind IN
                    ('repair','warranty','maintenance','complaint')),
  status          text NOT NULL DEFAULT 'open' CHECK (status IN
                    ('open','scheduled','in_progress','resolved','closed')),
  description     text NOT NULL,
  is_warranty     boolean NOT NULL DEFAULT false,
  assigned_to     uuid REFERENCES users(id),
  scheduled_at    timestamptz,
  resolved_at     timestamptz,
  resolution      text,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------
-- 11. Dokumentumok, értesítések, napló
-- ---------------------------------------------------------------------
-- Általános melléklet: fotó, PDF, rajz, aláírás; bármihez kapcsolható
CREATE TABLE attachments (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type   text NOT NULL,               -- 'survey_item','opening','quote'...
  entity_id     uuid NOT NULL,
  kind          text NOT NULL DEFAULT 'file' CHECK (kind IN
                  ('photo','drawing','signature','pdf','spreadsheet','file')),
  file_name     text NOT NULL,
  mime_type     text,
  size_bytes    bigint,
  storage_key   text NOT NULL,               -- objektumtár kulcs (S3/R2/...)
  caption       text,
  uploaded_by   uuid REFERENCES users(id),
  client_uuid   uuid,
  created_at    timestamptz NOT NULL DEFAULT now(),
  deleted_at    timestamptz
);
CREATE INDEX ON attachments (entity_type, entity_id);

CREATE TABLE notifications (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      uuid REFERENCES users(id),
  customer_id  uuid REFERENCES customers(id),
  channel      text NOT NULL CHECK (channel IN ('push','email','sms','in_app')),
  subject      text,
  body         text,
  entity_type  text,
  entity_id    uuid,
  scheduled_at timestamptz,
  sent_at      timestamptz,
  read_at      timestamptz
);

CREATE TABLE audit_log (
  id          bigserial PRIMARY KEY,
  user_id     uuid REFERENCES users(id),
  entity_type text NOT NULL,
  entity_id   uuid NOT NULL,
  action      text NOT NULL CHECK (action IN ('insert','update','delete')),
  changes     jsonb,
  at          timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON audit_log (entity_type, entity_id, at DESC);

CREATE TABLE settings (
  key    text PRIMARY KEY,
  value  jsonb NOT NULL                       -- cégadatok, alap ÁFA, árrés...
);

-- ---------------------------------------------------------------------
-- 12. Triggerek: updated_at automatikus frissítése
-- ---------------------------------------------------------------------
DO $$
DECLARE t text;
BEGIN
  FOR t IN
    SELECT table_name FROM information_schema.columns
    WHERE table_schema = 'public' AND column_name = 'updated_at'
  LOOP
    EXECUTE format(
      'CREATE TRIGGER trg_%I_updated BEFORE UPDATE ON %I
       FOR EACH ROW EXECUTE FUNCTION set_updated_at()', t, t);
  END LOOP;
END $$;

-- ---------------------------------------------------------------------
-- 13. Hasznos nézetek
-- ---------------------------------------------------------------------
-- Gyártói ajánlatok összehasonlítása tételenként
CREATE VIEW v_supplier_quote_comparison AS
SELECT
  r.project_id,
  l.survey_item_id,
  s.name                AS supplier,
  sq.id                 AS supplier_quote_id,
  l.line_cost,
  sq.lead_time_days,
  sq.valid_until,
  sq.is_selected,
  RANK() OVER (PARTITION BY l.survey_item_id ORDER BY l.line_cost) AS price_rank
FROM supplier_quote_lines l
JOIN supplier_quotes sq  ON sq.id = l.supplier_quote_id
JOIN rfq_recipients rr   ON rr.id = sq.rfq_recipient_id
JOIN rfqs r              ON r.id = rr.rfq_id
JOIN suppliers s         ON s.id = rr.supplier_id;

-- Nyitott ajánlatok utánkövetéshez
CREATE VIEW v_open_quotes AS
SELECT q.id, q.number, q.project_id, c.name AS customer, q.total_gross,
       q.sent_at, q.valid_until,
       (now()::date - q.sent_at::date) AS days_since_sent
FROM quotes q
JOIN projects p  ON p.id = q.project_id
JOIN customers c ON c.id = p.customer_id
WHERE q.status IN ('sent','viewed') AND q.deleted_at IS NULL;

-- Garancia hamarosan lejár
CREATE VIEW v_warranty_expiring AS
SELECT u.id, u.warranty_until, u.description, s.city, s.street, c.name AS customer
FROM installed_units u
JOIN sites s ON s.id = u.site_id
JOIN customers c ON c.id = s.customer_id
WHERE u.warranty_until BETWEEN current_date AND current_date + 60;

-- Projekt árrése (ajánlat nettó - beszerzési költség)
CREATE VIEW v_project_margin AS
SELECT q.project_id, q.id AS quote_id, q.total_net, q.total_cost,
       q.total_net - q.total_cost AS margin,
       CASE WHEN q.total_net = 0 THEN 0
            ELSE round((q.total_net - q.total_cost) / q.total_net * 100, 1)
       END AS margin_percent
FROM quotes q
WHERE q.status = 'accepted';
