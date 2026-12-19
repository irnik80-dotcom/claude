# Szabálytesztek

26 teszt a `firestore.rules` fájlhoz (ki mit láthat és írhat). Node 18+ és Java 11+ kell hozzá.

Futtatás a `firebase` mappából:

    npm install
    npm run test:rules

Az utolsó sor: „26 sikeres, 0 sikertelen". A „PERMISSION_DENIED" kiírások a tiltások, amiknek így kell lenniük.
