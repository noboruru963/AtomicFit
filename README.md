# AtomicFit

Hello everyone! AtomicFit is a local, mobile workout tracker that
helps busy workers and students work out, even when they are fatigued and stressed.

Our purpose is to help gym-goers achieve consistency,
not perfection, with our motto of "One percent of workout effort is better than zero percent".

The UI is a native Flutter port of the team's `index.html` prototype (the
`Argon-2.0` branch design), and the data lives in a real on-device SQLite
database.

Developed by Jonathan Gouw Alexandrio, Luiesrelio, and Alexander Marchiano,
for final projects of Software Requirements Engineering at the University of Jakarta International (UNIJI)

## Download & install

Grab the newest build from the **[Releases page](https://github.com/noboruru963/AtomicFit/releases/latest)** — no need to clone the repo or build anything.

1. Open the release page on your Android phone and download `AtomicFit-<version>.apk`.
2. When Android asks, allow installing from that source (Settings → Apps → Special access → Install unknown apps).
3. Open the downloaded file and install.

The release APK runs on Android 7.0 or newer. Accounts, workouts, sets and
settings are stored locally in SQLite; there is no account server. The Discover
screen loads exercise pictures from `exercise-dataset.com` when online, and
voice logging uses the phone's Android speech-recognition service (which may
use the network on some devices). Both degrade gracefully offline; manual
logging is always available.

## Architecture

```
lib/
├─ app/            app shell, router, bottom navigation, startup screens
├─ data/
│  ├─ db/          the database layer
│  │  ├─ app_database.dart        opens + migrates the SQLite database
│  │  ├─ schema.dart              tables, indexes, migration steps
│  │  ├─ sqlite_store.dart        AtomFitStore over the relational tables
│  │  ├─ exercise_repository.dart catalogue queries (search, filters, paging)
│  │  ├─ catalogue.dart           pure label/format/search rules
│  │  ├─ catalogue_loader.dart    asset -> Exercise records
│  │  ├─ password_hasher.dart     PBKDF2 password hashing + legacy upgrade
│  │  ├─ legacy_migration.dart    the previous JSON blob -> the database
│  │  └─ bootstrap.dart           first-run catalogue import
│  ├─ seed_data.dart demo programs, history and quiz questions
│  └─ store.dart                  the AtomFitStore seam
├─ models/         plain immutable records with a JSON envelope
├─ screens/        one file per screen
├─ services/       notifications, rest auto-open, speech source, validation
├─ state/          AppState core + feature part files and pure rules (calendar, progression, quiz, voice)
├─ strings.dart    every user-facing string
├─ theme/          colours, typography, shapes
└─ widgets/        the shared widget set
```

Dependency direction: `screens → state → data → models`. The UI never talks to
the database directly, and the persistence seam (`AtomFitStore` +
`ExerciseRepository`) is what a later Firebase backend would implement.

`lib/state/app_state.dart` keeps the persisted fields, setup, persistence, toast
and lifecycle methods. Feature actions live in focused part files on the same
library (`app_state_accounts.dart`, `app_state_settings.dart`,
`app_state_programs.dart`, `app_state_workout.dart`, `app_state_history.dart`,
`app_state_scheduling.dart`, `app_state_quiz.dart`, `app_state_catalogue.dart`,
`app_state_rest_timer.dart`). They extend the same `AppState` API, so screens do
not change.

## The database

| table         | holds                                                        |
|---------------|--------------------------------------------------------------|
| `accounts`    | e-mail, username, PBKDF2 password hash, personal details      |
| `exercises`   | the RepDB catalogue + the user's own exercises                |
| `programs`    | training programs and their exercises                         |
| `sessions`    | finished workouts (full / micro / stitched)                   |
| `set_logs`    | the logged sets of every session                              |
| `settings`    | preferences, theme, session flag                              |
| `app_state`   | active workout draft, quiz answers, per-account snapshots     |

* Passwords are **never** stored in clear text. Each account has a random salt
  and a versioned **PBKDF2-HMAC-SHA256** hash (60,000 iterations). Legacy
  single-round SHA-256 hashes from older builds are upgraded on the next
  successful login. Migrated legacy profiles are locked and require creating a
  fresh local account.
* Each local account has isolated programs, history, active workout, settings
  and scheduled workouts.
* The exercise catalogue is the [RepDB](https://repdb.co) free tier, bundled as
  `assets/data/exercise_catalogue.json` and imported once on first launch.
  Exercise pictures are loaded from `exercise-dataset.com`; offline they fall
  back to a placeholder.
* Data of the previous (JSON blob) build is moved into the database once by
  `LegacyMigration`. Registered passwords need at least 8 characters with a
  letter and a number.
* Third-party assets and their licences are listed in
  [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

## Running it

```bash
flutter pub get
flutter run                 # on a connected device or emulator
```

Android is the only target. The iOS, macOS, Linux, Windows and web runners were
removed to keep the repository focused; recreate any of them with
`flutter create . --platforms=<platform>` if it is ever needed.

## Release signing

Release builds are **not** signed with the debug key. The Gradle build reads
signing credentials from `android/key.properties` (ignored by git) or from
environment variables. Copy the template and fill in your own upload keystore:

```bash
cp android/key.properties.example android/key.properties
# edit android/key.properties: storeFile, storePassword, keyAlias, keyPassword
flutter build apk --release
flutter build appbundle --release
```

The same values can be supplied as `ANDROID_KEYSTORE_PATH`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`.
If release signing is missing, a release build fails with a clear error instead
of silently producing a debug-signed APK. For a local debug build use
`flutter build apk --debug`.

The release workflow (`.github/workflows/android_release.yml`) runs manually or
on `v*` tags. It needs four repository secrets:

| Secret                         | Meaning                                      |
|--------------------------------|----------------------------------------------|
| `ANDROID_KEYSTORE_BASE64`      | base64-encoded upload keystore (`.jks`)      |
| `ANDROID_KEYSTORE_PASSWORD`    | keystore password                            |
| `ANDROID_KEY_ALIAS`            | key alias inside the keystore                |
| `ANDROID_KEY_PASSWORD`         | password for that key                        |

The workflow builds `app-release.apk` and `app-release.aab` with no debug
fallback, uploads them as workflow artifacts, and attaches them to the GitHub
release when the run is for a version tag.

## Quality gates

```bash
dart format lib test
flutter analyze             # must report zero issues
flutter test
flutter build apk --debug   # local debug smoke build
```

The release workflow requires the signing secrets above before building a
release APK or App Bundle.

## Demo accounts

| user     | e-mail             | password      |
|----------|--------------------|---------------|
| `Joe123` | `joe@example.com`  | `password123` |
| `Alex`   | `alex@example.com` | `password123` |

Either the user name or the e-mail works as the sign-in identifier. Unknown
identifiers are not auto-registered; the app offers to create a new local
account instead.

## Demo script (about 3 minutes)

1. **Log in** — `joe@example.com` / `password123`.
2. **Personal details** — the first launch of an account asks for a user name,
   date of birth, gender, weight and height; the form rejects bad values and
   names the field.
3. **Home** — the calendar marks the days you trained, the monthly count is
   there, the quiz banner offers a program adjustment.
4. **Discover** — search `squat` (or any muscle, body part or equipment),
   pick a body-part pill, open a result for the instructions, illustrations
   and form tips, and add it to the workout.
5. **Workout** — log a set, watch the rest timer run, and finish the workout
   to see the summary.
6. **History** — the new session is at the top; the micro sessions can be
   stitched into one and unstitched again.
7. **Profile / Settings** — the personal details, the theme switch and the
   RepDB credits.
8. **Restart the app** — everything is still there: it lives in the database.

## Branches

The app lives on `main`; feature work is done on branches and merged through
pull requests.

## Known gaps

- Platform alarm, notification and rest-end auto-open paths still need a smoke
  test on a physical Android device.
- Exercise images need a network connection.
- Motion-sensor auto-count is simulated; the rep detector and voice parser are
  real, test-covered logic.
- The opt-in "Open AtomicFit when rest ends" alarm uses
  `USE_FULL_SCREEN_INTENT` and `SYSTEM_ALERT_WINDOW` to bring the workout
  forward; declining either permission falls back to the normal notification.
