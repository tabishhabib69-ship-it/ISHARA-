# Firestore rules tests (Messaging module)

Runs `../firestore.rules` on the local Firestore emulator (project `demo-ishara`,
never a real project) and exercises discovery, follows, connection requests,
conversations, messages, receipts, typing, deletes, blocking and the existing
`users/{uid}` rules with three registered accounts and a guest.

    npm install
    npm test

The script pins firebase-tools 13 because it works with Java 17; newer
firebase-tools need Java 21+ for the emulator.
