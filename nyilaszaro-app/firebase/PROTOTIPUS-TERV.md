# Prototípus terve

A cél, hogy a **legkockázatosabb dolgokat** bizonyítsuk, mielőtt az egész rendszert megépítjük. Mindegyik lépés végén van egy mérhető elfogadási feltétel.

## 0. Előkészítés (Tomi vagy te, kb. fél óra)
- Firebase-projekt létrehozása egy Google-fiókkal (az ingyenes Spark csomag).
- **Régió kiválasztása:** ezt később nem lehet megváltoztatni. Európai régió ajánlott.
- Bekapcsolni: Authentication (Google-belépés), Firestore, Hosting.
- A `firestore.rules` és a `firestore.indexes.json` feltöltése.
- Az első admin felhasználó kézi felvétele a `users` gyűjteménybe.

## 1. Google-belépés és szerepek
**Kész, ha:** egy felmérő-fiókkal belépve a felmérő a projekteket látja, az ajánlatokat nem. (A szabályok ezt már tesztelve tudják.)

## 2. Dinamikus felmérő űrlap, offline
Az űrlap a `productTypes` mezőiből épül fel, nem kézzel megírva.
**Kész, ha:** repülő üzemmódban fel lehet venni egy ügyfelet, egy projektet, 3 nyílást, 6 tételt a mintakatalógusból (`seed/productTypes.json`), és bekapcsolt wifi után minden megjelenik az irodai felületen.

## 3. Magyar diktálás
Az Android beépített felismerője szöveget ad, a szöveget az app mezőkre bontja. A legnagyobb kockázat a **magyar számok**.
Szabályalapú értelmező, mindenre egységtesztekkel. Példák, amiknek mennie kell:

| Mondott szöveg | Eredmény |
|---|---|
| „százhúsz szer százötven" | 1200 × 1500 mm (a 120 × 150 cm-nek tűnő értékből a program rákérdezéssel következtet mm-re) |
| „ezerkétszáz szer ezerötszáz" | 1200 × 1500 mm |
| „bukó nyíló, fehér, háromrétegű" | nyitásmód, szín, üvegezés kijelölve |
| „kilencven szer száztíz" | 900 × 1100 mm |

**Kész, ha:** 30 valódi felmérői mondat 90%-át hibátlanul kitölti, a maradékot rákérdezéssel javítja. A 30 mondatot Tomi mondja be a saját szavaival, ez az ellenőrzés legfontosabb része.

## 4. Fotók a Google Drive-ra
Sorba állítás offline, feltöltés online, `driveFileId` a tételben.
**Kész, ha:** 20 fotó feltöltése után mindegyik megnyílik az irodai felületen.

## 5. Irodai webes felület, első vágás
Projektek listája, felmérés tételei, és egy gomb: „Ajánlatkérés PDF-ben".
**Kész, ha:** egy valódi felmérésből 1 percen belül kész ajánlatkérő PDF lesz.

## Utána jön
Gyártói ajánlatok összehasonlítása, ügyfélajánlat PDF, online elfogadás, megrendelés, beépítés, számlázás. A sorrend a `../ADATMODELL.md` fázisai szerint.

## Mit kérek Tomitól a prototípushoz
1. A diktálandó mondatok (lásd 3. lépés): 30 darab, amit a helyszínen mondana.
2. Egy valódi felmérés minden adata (mérettől a fotókig).
3. Egy valódi gyártói ajánlatkérés és egy válasz.
4. Egy ügyfélajánlat mintája.
