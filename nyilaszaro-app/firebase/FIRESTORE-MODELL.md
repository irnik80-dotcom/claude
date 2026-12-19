# Adatmodell Firestore-ban

A korábbi PostgreSQL-séma (`../schema.sql`) gondolatai maradnak, de a Firestore dokumentum-adatbázis: nincsenek táblák és join-ok, hanem gyűjtemények és dokumentumok. Ez a fájl a fordítást írja le. A szabályok a `firestore.rules`-ban vannak, tesztekkel.

## 1. Szerkezet

```
users/{uid}                       felhasználó és szerepe
settings/{doc}                    cégadatok, ÁFA-kulcsok, alap árrés
counters/{name}                   sorszámlálók (csak online lépésben)

productCategories/{id}            ablak, ajtó, kapu, árnyékolás, motor, szolgáltatás
productTypes/{id}                 terméktípus + a mezői EGY dokumentumban
suppliers/{id}                    gyártók (csak iroda)
products/{id}                     gyártói termékek (csak iroda)
priceLists/{id}/items/{id}        árlisták (később)

customers/{id}
  sites/{id}                      helyszínek
projects/{id}                     az ügylet (központi fonal)
  activities/{id}                 hívás, jegyzet, állapotváltás
  surveys/{id}
    openings/{id}                 nyílások (Nappali bal ablak)
    items/{id}                    felmérési tételek (ár nélkül)
  rfqs/{id}                       gyártói ajánlatkérés
    supplierQuotes/{id}           beérkezett gyártói ajánlat soraival
  quotes/{id}                     ügyfélajánlat soraival (árrés, ár)
    events/{id}
  supplierOrders/{id}
  invoices/{id}, payments/{id}
  installJobs/{id}                beépítés: beosztás, készre jelentés, átvétel
projectFinancials/{projectId}     ár- és haszonösszesítés a kanbanhoz (csak iroda)

installedUnits/{id}               beépített termékek, garancia
serviceTickets/{id}               szerviz, hibabejelentés
publicQuotes/{token}              az ügyfélnek küldött, árrés nélküli ajánlat
```

## 2. Hogyan fordult le az SQL

| SQL | Firestore | Miért |
|---|---|---|
| `attribute_definitions` + `attribute_options` (2 tábla) | `productTypes/{id}.attributes[]`, beágyazva | A telefon egy olvasással megkapja az egész űrlapot, és offline is megvan |
| `survey_items.attributes` (jsonb) | `items/{id}.attributes` (map) | Ugyanaz, mint volt |
| `rfq_items`, `rfq_recipients` | az `rfqs/{id}` dokumentum tömbjei | Kicsi, mindig együtt kell |
| `supplier_quote_lines`, `quote_lines` | a szülő dokumentum `lines[]` tömbje | Egy ajánlat sorai mindig együtt mozognak. 1 MiB-os dokumentumkorlát mellett bőven elég |
| `v_supplier_quote_comparison` nézet | az app számolja a letöltött `supplierQuotes`-ból | Nincs join, de pár gyártónál ez gyors |
| `v_project_margin` | `projectFinancials/{id}` | Külön, mert a szabály dokumentumonként dönt |
| `attachments` | tételben `photos[]`: Drive-fájlazonosító | A kép a Google Drive-on van |
| `audit_log` | `activities` | Elég az ügyleten belüli napló |
| `number_sequences` | `counters` | Lásd 5. pont |

## 3. Mintadokumentumok

**`productTypes/pvc_window`** (a teljes minta: `seed/productTypes.json`)
```json
{ "name": "Műanyag ablak", "categoryId": "window", "pricingUnit": "m2", "active": true,
  "attributes": [
    { "key": "width_mm", "label": "Szélesség", "dataType": "number", "unit": "mm",
      "required": true, "affectsPrice": true, "voiceAliases": ["szélesség", "széles"] },
    { "key": "opening", "label": "Nyitásmód", "dataType": "choice", "required": true,
      "options": [ { "value": "tilt_turn", "label": "Bukó-nyíló", "voiceAliases": ["bukó nyíló"] } ] } ] }
```

**`projects/{pid}`**: ár nincs benne, ezért a felmérő és a szerelő is olvashatja
```json
{ "number": "P-2026-0001", "customerId": "c1", "customerName": "Minta Ügyfél",
  "siteLabel": "Debrecen, Minta utca 1.", "title": "Ablakcsere + garázskapu",
  "status": "surveyed", "ownerId": "uid_tomi", "nextActionAt": "<időbélyeg>",
  "counts": { "items": 6, "photos": 9, "missing": 1 }, "updatedAt": "<időbélyeg>" }
```

**`projects/{pid}/surveys/{sid}/items/{iid}`**
```json
{ "openingId": "o1", "parentItemId": null, "productTypeId": "pvc_window", "qty": 1,
  "attributes": { "width_mm": 1200, "height_mm": 1500, "opening": "tilt_turn", "color": "white" },
  "inputMethod": "voice", "voiceTranscript": "ablak százhúsz szer százötven ...",
  "photos": [ { "driveFileId": "1AbC...", "caption": "külső nézet" } ],
  "missingRequired": ["hinge"], "createdBy": "uid_surv", "updatedAt": "<időbélyeg>" }
```

**`projects/{pid}/quotes/{qid}`**: csak iroda
```json
{ "number": "AJ-2026-0001", "version": 1, "status": "draft", "validUntil": "2027-01-18",
  "variants": [ { "id": "A", "title": "Műanyag", "isChosen": false } ],
  "lines": [ { "variantId": "A", "surveyItemId": "i1", "type": "product",
               "description": "Műanyag ablak 1200 × 1500", "qty": 1, "unit": "db",
               "unitCost": 79900, "marginPercent": 30, "discountPercent": 0,
               "unitPriceNet": 103870, "vatPercent": 27,
               "source": { "rfqId": "r1", "supplierQuoteId": "sq2", "lineIndex": 0 } } ],
  "totals": { "net": 1295234, "vat": 349713, "gross": 1644947, "cost": 861500 } }
```

**`publicQuotes/{token}`**: az ügyfél ezt látja, árrés és beszerzési ár nélkül. A dokumentum azonosítója egy hosszú, véletlen token, és a link ebből készül.

## 4. Ki mit lát

| | admin | iroda | felmérő | szerelő | könyvelő |
|---|:-:|:-:|:-:|:-:|:-:|
| Ügyfelek, projektek, felmérés | ír | ír | ír | olvas | – |
| Terméktípusok | ír | ír | olvas | olvas | – |
| Gyártók, árlisták | ír | ír | – | – | – |
| Ajánlatkérés, gyártói árak | ír | ír | – | – | – |
| Ügyfélajánlat (beszerzés, árrés) | ír | ír | – | – | – |
| Számlák, kifizetések | ír | ír | – | – | ír |
| Beépítési munka | ír | ír | – | csak a sajátja, készre jelentés | – |

Az árak azért maradnak titokban, mert ár **soha nem kerül** a felmérésbe, a projekt dokumentumba vagy a beépítési munkába. Az árak mindig az iroda-only gyűjteményekben vannak.

## 5. Offline működés, amit tudni kell

- **Felmérés, tételek, fotók:** offline is írhatók, és később szinkronizálnak.
- **Sorszám (P-2026-0001):** sorszámot csak online lehet kiosztani. Offline létrehozott projekt ideiglenes azonosítóval él, és szinkron után kap sorszámot (az iroda gombnyomásra vagy az app első online lépésében).
- **Fotók:** a Drive-ra feltöltés csak online megy. Az app a képet a telefonon tartja, sorba állítja, és feltöltés után írja be a `driveFileId`-t.
- **Egyidejű szerkesztés:** ha két ember ugyanazt a tételt módosítja offline, az utolsó mentés nyer. Felmérésnél ez ritka, mert egy felmérőnek egy felmérése van.

## 6. Az ingyenes keret és a lekérdezések
Napi 50 000 olvasás és 20 000 írás az ingyenes keret. A szabályokban a `get()` is olvasásnak számít (felhasználónként egy a kéréshez). Két fontos szabály a fejlesztésnek:
1. A listanézeteknél mindig szűrni és limitálni kell (pl. a kanban csak a nyitott projekteket kéri).
2. A szerepet később **egyéni jogosultsági jelzőbe** (custom claim) lehet tenni, így a `get()` kiesik. Ezt a Firebase Admin SDK egy egyszeri laptopos szkripttel megteszi, szerver nem kell hozzá.
