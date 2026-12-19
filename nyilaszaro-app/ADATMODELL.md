# Adatmodell: nyílászáró- és kapuvállalkozás

Fájlok:
- `schema.sql`: a teljes PostgreSQL-séma (45 tábla, 4 nézet). Lefuttatva ellenőrizve.
- `seed.sql`: minta törzsadatok (terméktípusok, attribútumok, egy diktált minta ablak).

## 1. A fő gondolat

A termékek (ablak, kapu, zsaluzia, motor) mind más adatot kérnek. Ezért **nincs külön tábla minden terméktípusnak**. Helyette:

1. A `product_types` mondja meg, milyen típusok léteznek.
2. Az `attribute_definitions` mondja meg, milyen mezői vannak egy típusnak (szélesség, nyitásmód, szín...).
3. A `survey_items.attributes` (jsonb) tárolja a felmérés konkrét értékeit.

Új terméktípus vagy új mező felvétele **adat**, nem programozás. Tamás a beállításokban maga is felvehet például egy új árnyékolótípust.

A diktálás is ebből épül fel: minden mezőnek és választható értéknek vannak `voice_aliases` szinonimái. Az app ezek alapján rakja szét a „százhúsz szer százötven bukó nyíló fehér" mondatot mezőkre. A nyers szöveg a `voice_transcript` mezőben megmarad ellenőrzéshez.

## 2. Az adatok folyása

```mermaid
flowchart LR
  A[Ügyfél + Helyszín] --> B[Projekt]
  B --> C[Felmérés]
  C --> D[Nyílások]
  D --> E[Felmérési tételek]
  E --> F[Gyártói ajánlatkérés RFQ]
  F --> G[Gyártói ajánlatok]
  G --> H[Ügyfélajánlat]
  H --> I[Gyártói rendelés]
  H --> J[Számla és fizetés]
  I --> K[Beépítés]
  K --> L[Beépített termékek]
  L --> M[Garancia és szerviz]
```

## 3. Entitás-kapcsolati ábra (a fő táblák)

```mermaid
erDiagram
  customers ||--o{ sites : "helyszínei"
  customers ||--o{ projects : ""
  projects ||--o{ surveys : ""
  surveys ||--o{ openings : "nyílások"
  surveys ||--o{ survey_items : "tételek"
  openings ||--o{ survey_items : ""
  survey_items }o--|| product_types : "típusa"
  product_types ||--o{ attribute_definitions : "mezői"
  attribute_definitions ||--o{ attribute_options : "választékai"

  suppliers ||--o{ products : ""
  products }o--|| product_types : ""
  suppliers ||--o{ price_lists : ""
  price_lists ||--o{ price_list_items : ""

  projects ||--o{ rfqs : "ajánlatkérés"
  rfqs ||--o{ rfq_items : ""
  rfqs ||--o{ rfq_recipients : "több gyártónak"
  rfq_recipients ||--o{ supplier_quotes : "válasz"
  supplier_quotes ||--o{ supplier_quote_lines : ""
  supplier_quote_lines }o--|| survey_items : "melyik tételre"

  projects ||--o{ quotes : "ügyfélajánlat"
  quotes ||--o{ quote_variants : "A/B változat"
  quotes ||--o{ quote_lines : ""
  quote_lines }o--o| supplier_quote_lines : "beszerzési ár"

  projects ||--o{ supplier_orders : ""
  supplier_orders ||--o{ supplier_order_lines : ""
  projects ||--o{ invoices : ""
  projects ||--o{ installation_jobs : ""
  installation_jobs ||--o{ job_items : ""
  installation_jobs ||--o{ job_assignments : "szerelők"
  installation_jobs ||--o| handover_reports : "átadás"
  sites ||--o{ installed_units : "beépített termékek"
  installed_units ||--o{ service_tickets : "szerviz"
```

## 4. Táblacsoportok és szerepük

| Csoport | Táblák | Mire való |
|---|---|---|
| Felhasználók | `users`, `devices` | Szerepkörök (admin, iroda, felmérő, szerelő, könyvelő), `can_see_prices` jelző a szerelőknek |
| Ügyfél | `customers`, `customer_contacts`, `sites`, `projects`, `activities` | Ügyfél, több cím, a munka (projekt) mint fonal, hívás- és jegyzetnapló, visszahívás-emlékeztető |
| Katalógus | `suppliers`, `supplier_contacts`, `product_categories`, `product_types`, `attribute_definitions`, `attribute_options`, `products`, `price_lists`, `price_list_items`, `product_compatibility`, `vat_rates` | Gyártók, rugalmas terméksablonok, verziózott árlisták, kompatibilitás (melyik kapuhoz melyik motor) |
| Felmérés | `surveys`, `openings`, `survey_items` | A telefonos app adatai. Egy nyíláshoz több tétel is tartozhat (ablak + zsaluzia + szúnyogháló), a motor a kapu `parent_item_id` gyereke |
| Gyártói ajánlat | `rfqs`, `rfq_items`, `rfq_recipients`, `supplier_quotes`, `supplier_quote_lines` | Ajánlatkérés több gyártónak egyszerre, külön állapottal. A beérkezett árak a felmérési tételekhez kötve |
| Ügyfélajánlat | `quotes`, `quote_variants`, `quote_lines`, `quote_events` | Verziók, A/B változat, árrés és kedvezmény soronként, megtekintés- és elfogadáskövetés |
| Beszerzés | `supplier_orders`, `supplier_order_lines` | Rendelés a kiválasztott gyártónál, szállítás, hiányos vagy sérült tételek |
| Pénzügy | `invoices`, `payments` | Előleg, részszámla, végszámla, számlázóval összekötve (`external_id`), be- és kifizetések |
| Beépítés | `installation_jobs`, `job_assignments`, `job_items`, `handover_reports` | Naptár, szerelők beosztása, tételenkénti készre jelentés, aláírt átvétel |
| Utókövetés | `installed_units`, `service_tickets` | Mit építettünk be hova, garancialejárat, hibabejelentés |
| Rendszer | `attachments`, `notifications`, `audit_log`, `settings`, `number_sequences` | Fotó, PDF, aláírás bármihez, értesítések, ki mit módosított |

## 5. Ahogy a legfontosabb folyamatok az adatban látszanak

**Gyártók összehasonlítása.** A `v_supplier_quote_comparison` nézet tételenként sorba rendezi a gyártók árait (`price_rank`), mellé teszi a szállítási időt és az érvényességet. Az iroda ezt látja a képernyőn.

**Ügyfélár képzése.** Egy `quote_line` tárolja a beszerzési árat (`unit_cost`, a gyártói ajánlatból), az árrést, a kedvezményt, az ÁFÁ-t és az eredményül kapott ügyfélárat. Egy sor visszavezethető a gyártói ajánlat sorára (`supplier_quote_line_id`), így utólag látszik, melyik gyártó árából lett.

**Árrés.** A `quotes.total_cost` belső adat, az ügyfél nem látja. A `v_project_margin` nézet az elfogadott ajánlatokra mutatja a haszonkulcsot.

**Szerelő nem lát árat.** A `job_items` és `survey_items` táblában nincs ár. Az árak a `quote_*` és `supplier_*` táblákban vannak, amelyeket az API a szerepkör alapján zár le.

**Offline Android.** Minden azonosító UUID, így a telefon internet nélkül is létrehozhat felmérést, nyílást, tételt és fotót, és később ütközés nélkül szinkronizál. A `client_uuid` és az `updated_at` / `deleted_at` mezők ehhez kellenek.

## 6. Minta: egy diktált ablak a `survey_items` táblában

```json
{
  "product_type": "pvc_window",
  "quantity": 1,
  "attributes": {
    "width_mm": 1200, "height_mm": 1500,
    "opening": "tilt_turn", "color": "white", "glazing": "triple"
  },
  "input_method": "voice",
  "voice_transcript": "ablak százhúsz szer százötven bukó nyíló fehér háromrétegű"
}
```

## 7. Amit tudatosan még nem döntöttem el

| Kérdés | Miért függ Tamás válaszától |
|---|---|
| Árlistákból automatikus árképzés kell-e (`price_list_items.conditions` jsonb szabályai), vagy elég a gyártói ajánlat kézi rögzítése | Ha csak ajánlatkérésből dolgozik, az árlista-rész későbbre halasztható |
| Gyártói ajánlat automatikus beolvasása PDF-ből | Függ attól, milyen formátumban küldenek árat a gyártók |
| Raktárkészlet-nyilvántartás | Most nincs benne, mert rendelésre dolgoznak. Ha mégis van saját készlet, külön `stock_*` táblák jönnének |
| Rajzok (ablaknézet méretekkel) | Az `attachments` tárolja, de a rajz generálása külön feladat |
| Többcégesség, több telephely | Most egy cégre készült |

## 8. Javasolt építési sorrend az adatmodellre vetítve

1. **Felmérés:** `customers`, `sites`, `projects`, `surveys`, `openings`, `survey_items`, a katalógus attribútumai, `attachments`.
2. **Gyártói ajánlat:** `suppliers`, `rfqs`, `rfq_*`, `supplier_quotes`, `supplier_quote_lines`.
3. **Ügyfélajánlat:** `quotes`, `quote_lines`, `quote_variants`, `quote_events`.
4. **Munka lebonyolítása:** `supplier_orders`, `installation_jobs`, `job_*`, `handover_reports`.
5. **Zárás és utókövetés:** `invoices`, `payments`, `installed_units`, `service_tickets`, kimutatások.

A séma már most tartalmaz mindent, így a későbbi fázisok nem kényszerítenek átépítésre. Az első fázisban elég az 1–3. csoport tábláit használni.
