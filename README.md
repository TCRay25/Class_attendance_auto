# GSTU Smart Attendance

Cross-platform attendance app for Gopalganj Science and Technology University.
Flutter client, Supabase backend, BLE-assisted check-in, role-based dashboards,
admin approvals, course rosters, and CSV/Excel/PDF exports.

## Current status

- Flutter UI and demo backend are implemented and compiling.
- Supabase schema, RLS policies, RPCs, and demo seed are in
  `supabase/migrations/202612020001_initial_schema.sql`.
- Play Integrity Edge Function is in
  `supabase/functions/verify-integrity/index.ts`.
- Android manifest/build configuration for BLE is in place.
- Unit tests cover token encoding, RSSI filtering, CSV parsing, the offline
  queue, and the demo repository.

The app runs in **demo mode** when `SUPABASE_URL`/`SUPABASE_ANON_KEY` are empty
or when `DEMO_MODE=true`.

## Quick start (demo)

```powershell
flutter pub get
flutter run --dart-define=DEMO_MODE=true
```

Demo accounts:

| Role | Login | Password |
| --- | --- | --- |
| Admin | `admin@gstu.edu.bd` | `admin123` |
| Teacher | `teacher@gstu.edu.bd` | `teacher123` |
| Student | `2021001` | `student123` |
| Student | `2021002` | `student123` |

The demo seed includes CSE/EEE/BBA, semesters, courses, historical sessions,
one open CSE-3101 session, pending users, and a pending device request.

## Supabase setup

1. Create a Supabase project.
2. Apply the migration:
   - Dashboard: open **SQL Editor**, paste
     `supabase/migrations/202612020001_initial_schema.sql`, and run it.
   - Or with the Supabase CLI: `supabase db push`.
3. For the MVP, disable email confirmation under
   **Authentication > Providers > Email** (or confirm each account manually).
   Student accounts use synthetic emails such as
   `2021001@students.gstu.internal`.
4. Bootstrap the first admin. Register a teacher account in the app, then run:

```sql
update public.users
set role = 'admin', status = 'active'
where email = 'admin@your-domain.edu';
```

5. Deploy the integrity function and its secrets:

```powershell
supabase secrets set PLAY_INTEGRITY_PACKAGE_NAME=com.example.gstu_attendence
supabase secrets set GOOGLE_SERVICE_ACCOUNT_JSON="$(Get-Content -Raw service-account.json)"
supabase functions deploy verify-integrity
```

6. Run the app with Supabase and Play Integrity defines:

```powershell
flutter run --dart-define-from-file=env.json
```

Copy `env.example.json` to `env.json` first. `env.json` is ignored by git.

## Configuration

Flutter reads compile-time values through `--dart-define` or
`--dart-define-from-file=env.json`:

| Key | Purpose |
| --- | --- |
| `SUPABASE_URL` | Supabase project URL |
| `SUPABASE_ANON_KEY` | Supabase publishable/anon key |
| `INSTITUTION_NAME` | Full institution name |
| `INSTITUTION_SHORT_NAME` | Short name shown in the UI |
| `INSTITUTION_TIMEZONE` | IANA timezone, default `Asia/Dhaka` |
| `ANDROID_PACKAGE_NAME` | Must match the Android application ID |
| `PLAY_INTEGRITY_CLOUD_PROJECT_NUMBER` | Google Cloud project number |
| `DEMO_MODE` | Force the in-memory demo backend |

Supabase/Edge Function secrets live in `.env` (not read by Flutter). See
`.env.example`.

## Attendance model

- Teacher starts a session; the app advertises a rotating 16-byte BLE token
  every 30 seconds.
- Students scan the BLE signal, filter RSSI (median of 5, `-70 dBm` threshold,
  2 consecutive qualifying samples), and submit the token.
- Only `security definer` RPCs write attendance. The client never inserts
  attendance rows directly.
- Defaults: 75% attendance threshold, 10-minute late limit, 30-second token,
  5-minute offline grace, 3-hour maximum session.
- Tokens are `0xA7` + 3-byte session short ID + 4-byte time step +
  8-byte truncated HMAC-SHA256, encoded as unpadded base64url.
- BLE is assisted evidence, not proof of location. Teacher manual overrides and
  roll call are audited.

Android 12+ is required for BLE check-in. Older Android phones can still view
attendance and use teacher manual/roll-call flows.

## Play Integrity

1. Enable the **Play Integrity API** in Google Cloud.
2. Link the Cloud project to the Play Console app.
3. Create a service account with Play Integrity API access and download its
   JSON key.
4. Set `GOOGLE_SERVICE_ACCOUNT_JSON` as a Supabase secret.
5. Build a Play-recognized release and set
   `PLAY_INTEGRITY_CLOUD_PROJECT_NUMBER` plus `ANDROID_PACKAGE_NAME`.

The Edge Function checks package name, `PLAY_RECOGNIZED`, and
`MEETS_DEVICE_INTEGRITY` before calling `bind_device`.

## Android notes

- `compileSdk = 37`, `targetSdk = 37`, `minSdk = 24`.
- BLE permissions are declared in
  `android/app/src/main/AndroidManifest.xml`.
- `flutter_blue_plus 1.34.5` declares `compileSdk 33`; the root Gradle script
  raises only that module to 36 so its AndroidX dependencies resolve.
- `kotlin.incremental=false` is set in `android/gradle.properties` because the
  pub cache (C:) and project (E:) are on different Windows drives, which breaks
  Kotlin incremental caches.
- For production, change `applicationId`/`namespace` from
  `com.example.gstu_attendence` to the institution's package and update
  `ANDROID_PACKAGE_NAME`.

## Testing and analysis

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

`flutter analyze` currently reports no issues.

## Security notes

- `.env`, `env.json`, and service-account JSON files must never be committed.
- Device binding stores only a fingerprint hash and an HMAC secret; the secret
  stays in Android secure storage.
- `devices`, `device_change_requests`, and `valid_student_ids` are revoked from
  `anon`/`authenticated` and accessed only through admin/security-definer RPCs.
- Attendance writes are server-timed, idempotent, device-signed, and audited.

## Legacy backend

`backend/` is the old JSON/GPS prototype. It is not used by the Flutter app and
must not be deployed for production. The Supabase migration and RPCs replace it.
