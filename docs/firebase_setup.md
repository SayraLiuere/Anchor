# Firebase setup for cloud sync

Anchor runs fully on the phone without this. These steps switch on cloud sync
(design: `docs/database_design.html`). About 15 minutes, free (Spark plan).

## 1. Project and database

1. Go to https://console.firebase.google.com and **Create a project** (e.g. `anchor-study`).
   Google Analytics is not needed: switch it off.
2. **Build → Firestore Database → Create database**.
   - Location: **asia-southeast1 (Singapore)**. This cannot be changed later.
   - Start in **production mode**.
3. **Build → Authentication → Get started → Sign-in method → Email/Password → Enable**
   (only the first switch; leave "Email link" off).

## 2. Connect the Android app

1. Project overview → **Add app → Android**.
2. Android package name: `my.upm.fyp.psu_second_brain`. Nickname: Anchor. SHA-1 not needed.
3. Download **google-services.json** and put it at `android/app/google-services.json`.
   It holds project IDs, not secrets, but it is in `.gitignore` so the repo stays generic.
4. Skip the remaining console steps (the Gradle setup is already in the project).
5. Rebuild the app. Settings → Cloud sync now shows the sign-in screen
   instead of "Not set up in this build".

## 3. Rules

**Firestore Database → Rules**: replace everything with the contents of
`firebase/firestore.rules` and **Publish**.

## 4. Participant accounts

For each participant, **Authentication → Users → Add user**:

| Field    | Value                                   |
|----------|-----------------------------------------|
| Email    | `p07@anchor-study.local` (code, lower case) |
| Password | a 6-digit PIN                           |

The participant types only `P07` and the PIN in the app. The email address
is never used to send mail. Keep the code-to-person list on paper with the
consent forms, never in Firebase.

To stop a participant: Authentication → Users → ⋮ → Disable account.
To delete their data on request: Firestore → `users/{uid}` → delete document
and its subcollections, then delete the Auth user.

## 5. Admin (for the dashboard)

1. Add a user, e.g. `admin1@anchor-study.local`, with a strong password.
2. Copy its **User UID** from the Users list.
3. Firestore → **Start collection** `admins` → Document ID = that UID →
   one field `role` (string) = `researcher` → Save.

Admins can read every participant's data; nobody can write `admins` from an app.

## 6. Check it works

1. In the app: Settings → Cloud sync → sign in with `P07` and the PIN.
2. Read the consent screen → **I agree, start syncing**.
3. In the console, Firestore → `users` shows one document with `code: "P07"`
   and subcollections `daily`, `logs`, `blocks`, ...
4. Check a log document: no `context_note`, `app_label` or `app_package`.

## 7. Admin dashboard (`admin/`)

A read-only web page for the researcher: study overview, one page per
participant (screen time, risk, logs, triggers, nudges, evening review,
plans), CSV and JSON downloads. It never writes anything.

**Updating from an older build?** The rules gained `plans` and
`trigger_labels`: paste `firebase/firestore.rules` again and **Publish**
(step 3) *before* installing this app version. With the old rules, the
first plan or label upload is refused and that sync stops with a
permission error (the collections before it have already uploaded; it
finishes on the next sync after you publish).

1. **Project settings → General → Your apps → Add app → Web (`</>`)**.
   Nickname `anchor-admin`; leave Firebase Hosting unticked → Register.
2. Copy `admin/firebase-config.example.js` to `admin/firebase-config.js`
   (git ignores it) and paste the values from the `firebaseConfig` shown.
3. Run it on your laptop, from the project folder:
   ```
   python -m http.server 8080 --bind 127.0.0.1 --directory admin
   ```
   then open <http://localhost:8080> and sign in with the admin account
   from step 5. `localhost` is already an authorised domain for sign-in.
4. To look around without Firebase: <http://localhost:8080/?demo> shows
   made-up participants under a "Demo data" banner.

The page loads the Firebase JS SDK (10.12.2) from Google's CDN, so it needs
internet. Data is read once per sign-in; reload the page for fresh data.
Hosting it online (Firebase Hosting) is optional and can come later.

Tests for the dashboard's calculations: `node --test admin/stats.test.mjs`.
