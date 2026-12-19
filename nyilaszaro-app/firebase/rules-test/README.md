# Szabálytesztek

26 teszt a `firestore.rules` fájlhoz (ki mit láthat és írhat).

Futtatás (Node 18+, Java 11+ kell hozzá):

    npm i firebase-tools@13 @firebase/rules-unit-testing firebase
    npx firebase emulators:exec --only firestore --project demo-nyilaszaro "node rules.test.mjs"

A `firebase.json`-ben a szabályfájlra mutasson: `{"firestore":{"rules":"../firestore.rules"}}`.
