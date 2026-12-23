# Presente! (korábban Coniuga)

Igeragozás gyakorló négy nyelvre: 482 olasz és 306 spanyol ige (15 igeidő/mód), kb. 70 orosz és 70 lengyel ige szemléletpárokban (jelen, múlt, jövő, feltételes, felszólító), valamint 81 török ige (şimdiki, geniş, -di és -miş múlt, jövő, feltételes, felszólító), a rendhagyó alakok jelölve. Orosznál, lengyelnél és töröknél ezen felül ABC gyakorló, betűtábla és alapszókincs is van. A felület nyelve: magyar, lengyel, angol. A célnyelv (🇮🇹 / 🇪🇸 / 🇷🇺 / 🇵🇱 / 🇹🇷) a fejlécben váltható; az eredmények nyelvenként külön mentődnek, a napi cél és a haladás közös.

- `coniuga.html`: a forrás (ez fut Claude artifactként is).
- `docs/`: a nyilvános weboldal (GitHub Pages), saját bejelentkezéssel (Firebase). Fülek: Ragozás, Szójelentés (4 lehetőség közül), Mondatok (hiányzó ige), Fordítás (AI), Beszélgetés (AI), Olvasás (AI vagy saját szöveg), Kaland (AI-s lapozgatós könyv), Ismétlés (szókártyák), Hallás (diktálás, kiejtés), Nyelvtan (csak olasz), Igetár, Tanári nézet; a fejlécben a Haladás (napi cél, sorozat, jelvények, heti ranglista). Kiejtés és példamondat minden igéhez.
  A `docs/index.html` generált fájl. Ha a `coniuga.html` változik: `node tools/build-site.mjs`.
- `firestore.rules`: az adatbázis biztonsági szabályai (mindenki csak a saját profilját látja).

## Weboldal beüzemelése

### 1. Firebase-projekt (bejelentkezés + adatbázis), ingyenes
1. Nyisd meg: https://console.firebase.google.com → **Create a project** (Projekt létrehozása). Név pl. `coniuga`. A Google Analytics kikapcsolható.
2. A projekt főoldalán kattints a **`</>`** (Web) ikonra → becenév: `coniuga` → **Register app**. A *Firebase Hosting* jelölőnégyzetet ne pipáld be.
3. Megjelenik egy `const firebaseConfig = { ... }` blokk. Az értékeit másold be a `docs/firebase-config.js` fájlba (vagy küldd el Claude-nak, és ő beírja).
4. Bal menü **Build → Authentication → Get started** → **Sign-in method** fül:
   - **Google** → Enable → adj meg egy support e-mail-címet → Save.
   - **Email/Password** → Enable (csak az első kapcsoló) → Save.
5. **Authentication → Settings → Authorized domains → Add domain**: `irnik80-dotcom.github.io`
6. Bal menü **Build → Firestore Database → Create database** → helyszín: `eur3 (europe-west)` → **Start in production mode** → Create.
7. A Firestore **Rules** fülén töröld a meglévő szöveget, másold be a `firestore.rules` tartalmát → **Publish**.

### 2. GitHub Pages (a weboldal tárhelye), ingyenes
1. Ingyenes GitHub-fióknál a Pages csak nyilvános repóból működik: **Settings → General → Danger Zone → Change visibility → Make public**.
   (A repóban nincs titkos adat; a Firebase-beállítás nyilvánosnak készült, az adatokat a szabályok védik.)
2. Az `claude/italian-verb-practice-385vui` ágat olvaszd be a `main` ágba (Pull request → Merge).
3. **Settings → Pages** → Source: **Deploy from a branch** → Branch: `main`, mappa: **`/docs`** → Save.
4. 1–2 perc múlva az oldal elérhető: **https://irnik80-dotcom.github.io/claude/**
- `tools/sentences.txt`: a példamondatok forrása (a `coniuga.html`-be ágyazva).
- `tools/i18n-verbs.txt`, `tools/i18n-sentences.txt`: az igék jelentése és a példamondatok lengyelül és angolul (a `coniuga.html`-be ágyazva). A felület feliratai a `coniuga.html` `I18N` táblájában vannak.
- `tools/ai-prompts.js`: az AI-feladatok promptjai (a Worker importálja; a `coniuga.html`-be a `node tools/embed-prompts.mjs` másolja be).
- `tools/ai-worker.js` + `wrangler.toml`: a Cloudflare Worker (AI-közvetítő), a GitHubról automatikusan települ.
- `tools/engine-es.js`: a spanyol ragozó motor, igék és példamondatok; `tools/engine-slav.js`: az orosz és lengyel, `tools/engine-tr.js`: a török ragozó motor. Mindegyiket a `node tools/embed-engine.mjs` másolja a `coniuga.html`-be.
- `tools/new-verbs.py`: a 2. bővítés igéi (adatok + mondatok); `tools/embed-data.mjs`: a `tools/*.txt` adatfájlokat másolja a `coniuga.html`-be.

## AI Világok

Böngészős világszimulátor AI-államokkal: https://irnik80-dotcom.github.io/claude/ai-vilagok/ (forrás: `docs/ai-vilagok/`).
