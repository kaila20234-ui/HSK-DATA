# HSK-DATA

HSK-DATA is a Flutter Android app for airtime, data, bills, wallet activity,
and support. Live services are not configured in this workspace. The normal
startup blocks the service shell until Firebase is configured; a debug-only
developer flag can open its static preview. Preview balances, plans, and
transactions are placeholders, and service previews never make payments.

See [ARCHITECTURE.md](ARCHITECTURE.md) for the implementation details,
component connections, authentication and account setup flows, backend data
model, and current integration status.

## Run the Android app

```powershell
flutter pub get
flutter run -d 112173741I035382
```

The Android launcher label is **HSK-DATA**.
The Dart package is `hsk_data`, and the Android application ID is
`com.hskdata.mobile`.

### Configure a real Firebase project

Copy the template to the ignored local configuration file, then replace every
`YOUR_...` value with the Android app values from Firebase Console, including
the real project ID. Do not commit the local file. `.firebaserc` and
`lib/firebase_options.local.json` are ignored by Git. This project’s
`lib/firebase_options.dart` reads compile-time Dart defines; it deliberately
does not contain generated production Firebase options.

```powershell
Copy-Item .\firebase_options.example.json .\lib\firebase_options.local.json
```

To register separate Android apps and generate the real options for staging and
production, install the FlutterFire CLI and run these from the repository root.
Use the actual Firebase project IDs:

```powershell
dart pub global activate flutterfire_cli
flutterfire configure --project=<STAGING_PROJECT_ID> --platforms=android `
  --android-package-name=com.hskdata.mobile `
  --out=firebase_options.staging.generated.dart
flutterfire configure --project=<PRODUCTION_PROJECT_ID> --platforms=android `
  --android-package-name=com.hskdata.mobile `
  --out=firebase_options.production.generated.dart
```

The Firestore database location is permanent after creation. Set the required
Functions `FUNCTIONS_REGION` parameter to the region matching that database
location, and pass the same value to Flutter using
`--dart-define=FUNCTIONS_REGION=<REGION>`. The current default build region is
`us-central1`; change the Flutter define and Functions parameter together if
the database is in another supported region.

Copy `firebase_options.example.json` to `firebase_options.staging.json` and
`firebase_options.production.json`, then populate each from its corresponding
generated options file. These ignored Dart-define files select the project at
build time:

```powershell
flutter run -d <DEVICE_ID> --dart-define=FUNCTIONS_REGION=us-central1 `
  --dart-define-from-file=firebase_options.staging.json
flutter run -d <DEVICE_ID> --dart-define=FUNCTIONS_REGION=us-central1 `
  --dart-define-from-file=firebase_options.production.json
```

`FIREBASE_PROJECT_ID` and `FIREBASE_STORAGE_BUCKET` have no real-mode defaults.
The demo project and bucket and the emulator placeholder app options are
accepted only in debug emulator mode. Release builds reject emulator flags and
emulator placeholder options; missing or invalid real options block startup.

### Android release bundle

Release builds must be signed with an upload keystore, never the debug key.
Create `android/key.properties` with the keystore values below and use the
absolute path to the keystore in `storeFile`. Both `key.properties` and JKS
keystores are ignored by Git; do not commit them.

```properties
storePassword=<STORE_PASSWORD>
keyPassword=<KEY_PASSWORD>
keyAlias=<KEY_ALIAS>
storeFile=C:/absolute/path/to/upload-keystore.jks
```

The Android package ID is `com.hskdata.mobile`; the current version is
`1.0.0+1` (version name `1.0.0`, version code `1`). Increment the build number
for each Play Store upload. Build the production app bundle with Dart
obfuscation and retain `build/symbols` for crash symbolication:

```powershell
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols `
  --dart-define=FUNCTIONS_REGION=us-central1 `
  --dart-define-from-file=firebase_options.production.json
```

To build the staging app bundle instead, use
`--dart-define-from-file=firebase_options.staging.json`. Android R8 minification
is not enabled; Flutter’s `--obfuscate` applies to Dart code.

## App language

English, Hausa, Yoruba, and Igbo are available from **Profile > Preferences >
Language**. The selected language is saved on the device and applied
immediately. Flutter localization sources are in `lib/l10n/`; regenerate the
Dart localization classes after editing an ARB file with:

```powershell
flutter gen-l10n
```

Hausa, Yoruba, and Igbo strings are machine-translated and require review by
native speakers before production.

## Customer sign-in

Customers verify their phone by SMS when creating an account and immediately
set a 6-digit sign-in PIN. Returning customers sign in with phone number and PIN;
Firebase keeps their session on the device so reopening the app does not send
an SMS. If a customer forgets the PIN, they can choose **Verify by SMS**
and reset the PIN after proving they control the phone number. Existing
passwords remain accepted for compatibility until reset. PINs and passwords
are stored as salted hashes by Cloud Functions, not as plaintext or in the
client. Five incorrect attempts lock sign-in for 15 minutes.

## Local Firebase emulator development

The Firebase emulators let the app test phone sign-in, server-side account
creation, profile photos, and wallet flows locally. They do not send real SMS
or move real money.

The emulator ports are configured in `firebase.json`, including Authentication
on `9099` and Storage on `9199`. In PowerShell, start the emulators from the
project root:

```powershell
.\scripts\emulators.ps1
```

The script sets `JAVA_HOME` to Android Studio's bundled JBR, checks the
configured emulator ports and stops only listeners it can identify as Firebase
emulator processes. It reports unrelated port owners without stopping them.
It builds the Functions code, then starts Auth, Firestore, and Functions with
emulator state imported from and exported to the ignored `emulator-data/`
directory. If Android Studio is installed elsewhere, pass its JBR path:

```powershell
.\scripts\emulators.ps1 -JavaHome "D:\Android Studio\jbr"
```

If you use a non-default Firebase project ID, pass the same ID to the script
and the app's `FIREBASE_PROJECT_ID` Dart define.

Keep this terminal open while using the app. You can also start the app from
VS Code with **Run and Debug** (`Ctrl+Shift+D`) by selecting one of the
included launch configurations:

| Configuration | Setup |
| --- | --- |
| **HSK emulator (Android Studio)** | Start an Android Studio virtual device first. It targets `emulator-5554` and connects to the host at `10.0.2.2`. |
| **HSK emulator (USB phone)** | Connect and authorize the phone, select it as the VS Code Flutter device, then start the app. The configuration uses `127.0.0.1`; run the ADB reverse commands below first. |
| **HSK skip auth** | Opens the static development preview without Firebase. This is not emulator-backed authentication or a payment flow. |

With an Android phone attached over USB and USB debugging authorized, open a
second PowerShell window and forward the emulator ports:

```powershell
adb -s 112173741I035382 reverse tcp:9099 tcp:9099
adb -s 112173741I035382 reverse tcp:8080 tcp:8080
adb -s 112173741I035382 reverse tcp:5001 tcp:5001
```

The app defaults to `10.0.2.2`, the Android Studio emulator's host address.
For a USB-connected phone, override it with `127.0.0.1`; ADB reverse forwards
the emulator ports from the phone to the computer. Local HTTP is allowed only
by the Android debug manifest, not release builds.

To launch manually instead of using VS Code:

```powershell
# USB-connected Android phone (recommended for this project):
flutter run -d 112173741I035382 `
  --dart-define=USE_FIREBASE_EMULATORS=true `
  --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1

# Android Studio emulator:
flutter run -d emulator-5554 `
  --dart-define=USE_FIREBASE_EMULATORS=true `
  --dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2
```

The app uses the demo project ID and connects to the local Auth, Firestore,
and Functions emulators in this mode. The emulator mode is refused in release
builds. SMS codes are simulated by the Auth emulator and printed in its
terminal/UI; they are not delivered to a real phone. Use `adb reverse` for an
Android Studio emulator too, replacing the device ID with its ID from
`flutter devices`.
Push-token registration requires a real Firebase project and is disabled in
emulator mode; notification preferences can still be tested against the
Functions emulator.

### Test profile photo storage

The emulator script starts Storage with the owner-only rules in `storage.rules`.
Sign in using Dev sign-in or phone sign-in, open **Profile**, choose **Edit
profile photo**, and upload an image. The saved photo should appear after
leaving and reopening Profile. Remove it and confirm the avatar returns to its
initials. The Storage Emulator UI is available at
`http://127.0.0.1:4000/storage`.

Only JPEG, PNG, and WebP images up to 5 MiB are accepted. The Flutter client
checks the image bytes and size, and Storage rules independently enforce the
owner, content-type, and size restrictions.

### Seed and test wallet transactions

With the emulators running, seed the catalog from the repository root. The
seed script refuses to run unless the Firestore emulator host is set:

```powershell
$env:FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080"
$env:GCLOUD_PROJECT = "demo-hsk-data"
npm --prefix functions run seed:catalog
```

The default server-side mock provider succeeds for ordinary destinations,
returns a confirmed failure for a phone/account destination ending in `0000`,
and leaves a destination ending in `9999` pending for reconciliation testing.
It is restricted to the Functions emulator. Production purchases and internal
transfers fail with a clear "Service not available yet" response until real
fulfilment is configured.
Test funding is DEV ONLY, works only in the Functions emulator, and credits a
fixed ₦1,000 per call.
Airtime accepts a typed amount from ₦100 to ₦100,000; the server validates and
charges that exact amount. Data and bill plans continue to use their active
catalog prices.

Run the callable integration tests while Auth, Firestore, and Functions
emulators are running:

```powershell
$env:RUN_WALLET_EMULATOR_TESTS = "true"
npm --prefix functions run test:emulator
Remove-Item Env:RUN_WALLET_EMULATOR_TESTS
```

The emulator test suite creates isolated email/password users and verifies
catalog/wallet reads, authoritative catalog pricing, idempotency, refunds,
pending transactions, transfer double-entry, self-transfer rejection, and
concurrent purchase balance protection. It also verifies support report
storage, authentication-derived ownership, input validation, and the hourly
submission limit. It refuses non-loopback emulator hosts.

### Backfill wallet totals

Wallet summaries use aggregate totals stored on each wallet. Older wallets are
backfilled automatically the first time their summary or a ledger mutation
needs the missing totals. To migrate the remaining wallets, run the resumable
backfill from the repository root. It is a dry run unless `--apply` is passed;
progress is checkpointed in `migrationState/walletTotalsBackfill`:

```powershell
node .\functions\scripts\backfill-wallet-totals.cjs `
  --project <PROJECT_ID>
node .\functions\scripts\backfill-wallet-totals.cjs `
  --project <PROJECT_ID> --apply --confirm-production
```

Real-project writes require `--confirm-production`. For an emulator, set
`FIRESTORE_EMULATOR_HOST=127.0.0.1:8080` and omit that flag.

## VTpass provider setup

The server can use VTpass for airtime, data, electricity, and TV. Start with a
VTpass **sandbox** account and credentials. VTpass's integration guide says
live access is provisioned after sandbox testing. Use `WALLET_PROVIDER=vtpass`
in the Functions deployment environment, and choose `VTPASS_BASE_URL` when
deploying:

| Environment | `VTPASS_BASE_URL` |
| --- | --- |
| Sandbox | `https://sandbox.vtpass.com/api` |
| Live | `https://vtpass.com/api` |

`APP_ENV` is a required Functions parameter with no default; choose only
`staging` or `production`. Set it alongside `VTPASS_BASE_URL` in the ignored
`functions/.env.<project-id>` file used for that deployment, or provide both
parameters through the deployment environment:

```dotenv
# Staging project
APP_ENV=staging
VTPASS_BASE_URL=https://sandbox.vtpass.com/api
```

For production, set `APP_ENV=production` and
`VTPASS_BASE_URL=https://vtpass.com/api`. Paystack credentials are secrets, not
`.env` values. The Functions guard rejects mismatched environment, provider
host, or Paystack key mode; the emulator startup script selects staging and
uses a local placeholder test-mode key.

### Functions region and runtime sizing

`FUNCTIONS_REGION` is required and has no default. It must match the selected
Flutter `--dart-define=FUNCTIONS_REGION=...` and should match the Firestore
database location. A Firestore location cannot be changed after the database
is created. `functions/.env.local` uses `FUNCTIONS_REGION=us-central1` for the
local emulator.

The Functions runtime options are configurable with `FUNCTION_MAX_INSTANCES`
(100), `FUNCTION_CONCURRENCY` (40), `FUNCTION_MEMORY` (`512MiB`), and
`FUNCTION_TIMEOUT_SECONDS` (120). Hot-path functions use
`MIN_INSTANCES_HOT`; set it to `0` in staging. Admin functions are capped by
`ADMIN_MAX_INSTANCES` (2) and support submission by `SUPPORT_MAX_INSTANCES`
(3). Firestore triggers use `FUNCTION_TRIGGER_MAX_INSTANCES` (10), scheduled
functions use `FUNCTION_SCHEDULED_MAX_INSTANCES` (1),
`FUNCTION_RECONCILIATION_TIMEOUT_SECONDS` (300), and
`FUNCTION_MONITOR_TIMEOUT_SECONDS` (60). The VTpass balance alert and hard-floor values are
`VTPASS_MIN_BALANCE_KOBO` (10,000,000) and `VTPASS_HARD_FLOOR_KOBO`
(1,000,000). `PROVIDER_OUTCOME_THRESHOLD` defaults to 5; the purchase circuit
opens after more than that many unknown or insufficient-balance outcomes in a
10-minute window. The status document is cached for 15 seconds per instance.
An admin can close the circuit with the `closeProviderCircuitBreaker` callable.

The VTpass client uses 20-second HTTP timeouts. Purchase (`pay`) is never
retried; status requery can retry twice. Paystack initialization is not retried,
while verification can retry twice. Terminal transaction notifications are
sent asynchronously by a status-change trigger with a Firestore idempotency
marker; push delivery is no longer awaited in the purchase request.

Set all credentials as Firebase Functions secrets; do not put their values in
source code or logs:

```powershell
firebase functions:secrets:set VTPASS_API_KEY --project <PROJECT_ID>
firebase functions:secrets:set VTPASS_SECRET_KEY --project <PROJECT_ID>
firebase functions:secrets:set VTPASS_PUBLIC_KEY --project <PROJECT_ID>
firebase functions:secrets:set PAYSTACK_SECRET_KEY --project <PROJECT_ID>
firebase functions:secrets:set PAYSTACK_WEBHOOK_SIGNING_SECRET --project <PROJECT_ID>
```

The `api-key` and `secret-key` headers authenticate POST requests. GET
variation requests use `api-key` and `public-key`. Select **all** or **API
keys** under API Authentication in the VTpass account. Keep sandbox and live
credentials separate. Production transactions stay disabled until live VTpass
credentials, the live API base URL, and both Paystack secrets are configured.
Paystack wallet funding is the production wallet-funding route; the client
never credits a balance.

The scheduled balance monitor uses VTpass's documented
[Get VTpass Wallet Balance](https://vtpass.com/documentation/get-vtpass-wallet-balance/)
endpoint (`GET /api/balance`); GET authentication is `api-key` plus
`public-key`. It alerts at most once per hour below the configured minimum and
opens the purchase circuit below the hard floor. Low/unknown provider outcomes
also open the purchase circuit after crossing the configured 10-minute
threshold. These controls do not automatically refund transactions whose
provider outcome is unknown.

The VTpass-to-catalog mapping is fixed in the Functions provider. The catalog
`network` values must match the left column:

| Our service | Catalog network | VTpass `serviceID` | Purchase biller/variation fields |
| --- | --- | --- | --- |
| airtime | `mtn` | `mtn` | `phone`, `amount` |
| airtime | `airtel` | `airtel` | `phone`, `amount` |
| airtime | `glo` | `glo` | `phone`, `amount` |
| airtime | `9mobile` | `etisalat` | `phone`, `amount` |
| data | `mtn` | `mtn-data` | `billersCode=phone`, `variation_code=planCode` |
| data | `airtel` | `airtel-data` | `billersCode=phone`, `variation_code=planCode` |
| data | `glo` | `glo-data` | `billersCode=phone`, `variation_code=planCode` |
| data | `9mobile` | `etisalat-data` | `billersCode=phone`, `variation_code=planCode` |
| electricity | `eko` | `eko-electric` | `billersCode=meterNumber`, `variation_code=meterType` |
| electricity | `ikeja` | `ikeja-electric` | `billersCode=meterNumber`, `variation_code=meterType` |
| electricity | `abuja` | `abuja-electric` | `billersCode=meterNumber`, `variation_code=meterType` |
| tv | `dstv` | `dstv` | `billersCode=smartcardNumber`, `variation_code=planCode` |
| tv | `gotv` | `gotv` | `billersCode=smartcardNumber`, `variation_code=planCode` |
| tv | `startimes` | `startimes` | `billersCode=smartcardNumber`, `variation_code=planCode` |

For data and TV, `planCode` must be the exact `variation_code` returned by
VTpass's `service-variations` endpoint; keep catalog prices aligned with those
variations. VTpass's electricity documentation specifies `prepaid` or
`postpaid` as the electricity `variation_code`, so the verified meter type is
used there instead of the catalog plan code. Airtime has no variation code.
Unknown provider/network mappings are rejected before the wallet is debited.
Electricity and TV payments require the signed-in user's verified profile
phone because VTpass requires a `phone` field. Meter and smartcard purchases
must pass the corresponding server verification callable before PIN entry.

For sandbox testing, VTpass documents these scenarios:

| Product | Sandbox scenario phone | Simulated result |
| --- | --- | --- |
| Airtime and data (all documented networks) | `08011111111` | Success |
| Airtime and data (all documented networks) | `201000000000` | Pending |
| Airtime and data (all documented networks) | `500000000000` | Unexpected response |
| Airtime and data (all documented networks) | `400000000000` | No response |
| Airtime and data (all documented networks) | `300000000000` | Timeout |

Other sandbox biller test inputs:

| Product | Biller test input | Verification test input |
| --- | --- | --- |
| Prepaid electricity | `1111111111111` | `1111111111111` |
| Postpaid electricity | `1010101010101` | `1010101010101` |
| DStv, GOtv, and StarTimes | `1212121212` | `1212121212` |

Use these phone values only when `WALLET_PROVIDER=vtpass` and
`VTPASS_BASE_URL` uses the `sandbox.vtpass.com` host. Other phone values follow
the normal Nigerian phone validation. In a non-release Flutter build, the
scenario numbers are accepted only when this define is enabled:

```powershell
flutter run --dart-define=ALLOW_SANDBOX_TEST_PHONES=true
```

The client ignores the flag in release builds, and the server rejects scenario
phones against the live VTpass URL regardless of client settings. Other test
biller values simulate failure. Test timeouts and all unclear responses as
pending, then requery with the original request ID. The server creates that ID
once, stores it on the transaction, and reuses it for pay and requery. Only
code `000` with transaction status `delivered` is successful. Unknown or
ambiguous results do not trigger refunds.

VTpass response code `027` means the request IP is not whitelisted. Ask VTpass
support whether sandbox and live require a whitelisted outbound IP, and, if so,
what stable egress IP they need. Do not assume a Cloud Functions outbound IP
is static.

## Production catalog seeding

The production seeder uses Firebase Application Default Credentials and
requires an explicit project, `--confirm-production`, and an interactive
confirmation. Authenticate with the intended operator account (for example,
`gcloud auth application-default login`) and ensure it has Firestore read/write
access to the target project.

Copy the example file, replace every placeholder with approved catalog values,
and set `active` deliberately:

```powershell
Copy-Item functions\scripts\catalog.production.example.json `
  functions\scripts\catalog.production.json
```

From the repository root, review the printed field-by-field diff and type the
exact project ID when prompted:

```powershell
$projectId = Read-Host "Production Firebase project ID"
npm --prefix functions run seed:catalog:production -- `
  --project $projectId `
  --file scripts/catalog.production.json `
  --confirm-production
```

The JSON contains an `items` array with `service`, `network`, `planCode`,
`name`, `validity`, positive integer `priceKobo`, and boolean `active`.
`specialPriceKobo` is optional, must be positive and no greater than
`priceKobo`, and is removed from an existing item when omitted. Services are
`airtime`, `data`, `electricity`, and `tv`. Each document ID is deterministic
from its service, network, and plan code. The seeder only adds or updates those
documents; it never deletes catalog documents. It refuses to run whenever
`FIRESTORE_EMULATOR_HOST` is set. The example prices are placeholders and must
not be used for live service.

The Functions backend also has admin-only callables for listing data-plan
prices, setting each plan's regular and shared special price in kobo, and
listing/searching users and marking an existing user as a special account.
The Flutter web admin portal is built separately from the customer app:

```powershell
flutter build web -t lib/admin_main.dart --base-href /admin/ `
  -o build/admin-web `
  --dart-define-from-file=lib/firebase_options.local.json
```

Configure a Firebase **Web app** in the project and add the admin site's host
to Firebase Authentication's authorized domains. The admin portal uses
email OTP and does not send Firebase phone-auth SMS messages. Admin accounts
must have an email address marked verified in Firebase Authentication.
Set `FIREBASE_WEB_APP_ID`, `FIREBASE_AUTH_DOMAIN`, and a Firebase App Check
reCAPTCHA v3 site key in the ignored local options file. App Check must be
configured for the Web app before production use.

Configure SMTP credentials in Firebase Secret Manager; do not put these in
the Flutter app, Dart defines, or source control:

```powershell
firebase functions:secrets:set ADMIN_SMTP_HOST
firebase functions:secrets:set ADMIN_SMTP_PORT
firebase functions:secrets:set ADMIN_SMTP_USER
firebase functions:secrets:set ADMIN_SMTP_PASSWORD
firebase functions:secrets:set ADMIN_SMTP_FROM
firebase functions:secrets:set ADMIN_OTP_HASH_SECRET
```

Use a randomly generated `ADMIN_OTP_HASH_SECRET` of at least 32 characters.
After setting or rotating secrets, deploy the Functions that use them. Codes
expire after five minutes, have at most five verification attempts, and are
limited to five emails per admin per hour with a one-minute resend cooldown.
The Functions emulator returns a local-only test code in its response instead
of sending SMTP mail.

The initial administrator must be granted by a trusted operator using
Application Default Credentials, not from the portal:

```powershell
gcloud auth application-default login
npm --prefix functions run set-admin-claim -- --project <PROJECT_ID> `
  --uid <FIREBASE_AUTH_USER_ID> --action grant --confirm
```

Use `--action revoke` to remove administrator access. The script preserves
other custom claims and refuses to run when emulator environment variables are
set. After changing a claim, sign out and back in to refresh the ID token.

The portal signs in with a one-time email code and requires a verified email
and the `admin: true` Firebase Auth custom claim. Data purchases use the
server-selected price and retain the charged amount in the transaction record.
Price changes and special-account changes are audited; the web interface never
has direct Firestore access.

Support contact details are centralized in `lib/data/support_config.dart`.
Signed-in users can send a problem report from **Profile > Help & support**;
Functions stores it in `supportRequests` and permits at most three reports per
user in a rolling hourly window. The `supportRateLimits/{uid}` collection is
server-managed and remains inaccessible to clients under the deny-all Firestore
rules.

## Requirements before live launch

Cloud Functions are configured for Node.js 22. `FUNCTIONS_REGION` is required;
the mock service provider has no required secrets and `WALLET_PROVIDER` defaults
to `mock`; it is available only in the Functions emulator. Production airtime,
data, electricity, and TV purchases require the VTpass live configuration above.
Internal HSK-DATA-to-HSK-DATA transfers use atomic ledger entries and do not
depend on VTpass, but they are not bank payouts. SMTP secrets are required to
enable production admin email OTP. `FUNCTIONS_EMULATOR` is managed by Firebase.
Never set `FUNCTIONS_EMULATOR`, `FIREBASE_DEBUG_MODE`, or
`FIRESTORE_EMULATOR_HOST` in any `functions/.env*` file or deploy configuration.
The deployment environment is selected with `APP_ENV`; keep emulator-only
environment variables out of all deploy configurations.

### Paystack wallet funding

Wallet funding uses Paystack transaction initialization and server-side
verification. The default amount bounds are in `functions/src/limits.ts` and
are configurable with `WALLET_FUNDING_MIN_AMOUNT_KOBO` and
`WALLET_FUNDING_MAX_AMOUNT_KOBO`. Set the Paystack secret key and webhook
signing secret for the Firebase project:

```powershell
$projectId = Read-Host "Firebase project ID"
firebase functions:secrets:set PAYSTACK_SECRET_KEY --project $projectId
firebase functions:secrets:set PAYSTACK_WEBHOOK_SIGNING_SECRET --project $projectId
```

In the Paystack dashboard, open **Settings > API Keys & Webhooks** and set the
webhook URL to
`https://us-central1-<project-id>.cloudfunctions.net/paystackWebhook`.
Configure the test-mode dashboard and live-mode dashboard separately; use the
matching API key and webhook signing secret for each Firebase environment.
Never use a live secret in a test deployment.

`reconcileProcessingTransactions` is a Functions v2 scheduled function
configured to run every five minutes. When deployed, Firebase provisions its
Cloud Scheduler job in the configured Functions region; the project must have
Cloud Scheduler enabled and billing configured. This has not been deployed or
verified in the Firebase Console.

### Tomorrow: staging test and production switch

1. Generate real FlutterFire options separately for staging and production as
   described above. Copy `firebase_options.staging.json.example` to
   `firebase_options.staging.json`, and the production example to
   `firebase_options.production.json`; populate each with its own Firebase
   project values. Copy `functions/.env.staging.example` to
   `functions/.env.<STAGING_PROJECT_ID>` and
   `functions/.env.production.example` to
   `functions/.env.<PRODUCTION_PROJECT_ID>`. Replace every `REPLACE_ME_` value
   with the selected region, runtime limits, approved payment limits, and
   customer email domain. Keep project IDs and options matched. Copy
   replace the sandbox variation codes and prices in `catalog.staging.json`
   locally. For production, copy
   `catalog.production.example.json` to `catalog.production.json` and enter
   live variation codes and approved prices. These local configuration files
   are ignored; never put payment credentials or other secrets in them.
2. Set credentials directly into Secret Manager using hidden prompts. From
   PowerShell run
   `.\scripts\set-secrets.ps1 --project <STAGING_PROJECT_ID>`; from Bash run
   `bash ./scripts/set-secrets.sh --project <STAGING_PROJECT_ID>`. Repeat for the
   production project only when its live credentials are ready. The scripts
   cover Paystack, VTpass, admin OTP, and SMTP secrets; a blank
   `ADMIN_OTP_HASH_SECRET` prompt generates a random 48-byte secret. Secret
   input is sent to Firebase CLI through standard input and is not saved to
   disk or printed.
3. Before deployment, run
   `npm --prefix functions run preflight -- --env staging`. It checks the
   selected project options, project-specific Functions parameters, Paystack
   key mode, VTpass host, catalog values, and required Firestore indexes. It
   reports only pass/fail for the Paystack key. Resolve every placeholder
   before proceeding.
4. Deploy the staging project:
   `firebase deploy --project <STAGING_PROJECT_ID>`. Configure test-mode
   Paystack and sandbox VTpass credentials only. The Functions deployment
   reads its non-secret parameters from
   `functions/.env.<STAGING_PROJECT_ID>`.
5. In the **Paystack test-mode** dashboard, open **Settings > API Keys &
   Webhooks** and set the webhook URL to
   `https://<FUNCTIONS_REGION>-<STAGING_PROJECT_ID>.cloudfunctions.net/paystackWebhook`.
   Save the test-mode signing secret to the same staging project. Test and
   live dashboards have separate webhook URLs and signing secrets.
6. Seed the staging catalog after reviewing its contents:
   `npm --prefix functions run seed:catalog:staging -- --project <STAGING_PROJECT_ID> --file ..\catalog.staging.json --confirm-staging`.
   The command requires typing the exact staging project ID before writing.
7. Build and install the staging debug app with its region and Firebase options:
   `flutter run --dart-define=FUNCTIONS_REGION=<FUNCTIONS_REGION> --dart-define=ALLOW_SANDBOX_TEST_PHONES=true --dart-define-from-file=firebase_options.staging.json`.
   Exercise VTpass sandbox airtime/data scenarios: `08011111111` should
   succeed, `201000000000` should remain pending, `400000000000` simulates no
   response, `300000000000` simulates timeout, and `500000000000` simulates an
   unexpected response. Confirm ambiguous outcomes remain pending and verify
   by requery; do not infer a refund from a timeout. Test the funding webhook
   and missed-webhook verification in Paystack test mode as well.
8. For the production switch, populate and independently review
   `catalog.production.json`, the production options and project-specific
   parameters, and live VTpass/Paystack credentials. Run
   `npm --prefix functions run preflight -- --env production`, deploy only
   with the production project ID, set the **live-mode** Paystack webhook URL
   to `https://<FUNCTIONS_REGION>-<PRODUCTION_PROJECT_ID>.cloudfunctions.net/paystackWebhook`,
   and seed with the production seeder's `--confirm-production` safeguard.
   Build the release bundle with `firebase_options.production.json`; never
   enable sandbox test phones in a release build.

Create the provider accounts before enabling real services:

1. Create a Firebase project and register the Android app with package
   `com.hskdata.mobile`, enable **Phone** in Authentication, and configure
   allowed SMS regions and any billing/quotas required by Firebase.
2. Open accounts with VTPass (or another airtime/bill provider) and a payment
   processor such as Paystack. Obtain sandbox credentials first.
3. To issue bank-transfer account numbers and receive real transfers, obtain
   an integration with a licensed virtual-account/banking provider. The
   internally generated HSK-DATA identifier is not a bank account number.
4. Add the Android app's SHA-1 and SHA-256 signing fingerprints in Firebase.
   From PowerShell, run `Set-Location android; .\gradlew signingReport`.
5. Copy `firebase_options.example.json` to the ignored local file
   `firebase_options.local.json`. Replace its values with the Android Firebase
   app's API key, app ID, sender ID, project ID, and the Firebase Storage
   bucket name. These are Firebase app configuration values, not provider
   payment secrets.
6. Enable App Check for the Android app in the Firebase console. To test the
   real project from a debug build (without `USE_FIREBASE_EMULATORS`), run:

   ```powershell
   flutter run -d <DEVICE_ID> --dart-define-from-file=lib/firebase_options.local.json
   ```

   The Android debug provider prints a message containing **“Enter this debug
   secret into the allow list”** and the token. It appears in the `flutter run`
   output; if needed, view Android logs in another PowerShell window:

   ```powershell
   adb -s <DEVICE_ID> logcat -s DebugAppCheckProvider
   ```

   In Firebase Console, open **App Check** for the real project, select the
   registered Android app (`com.hskdata.mobile`), open **Manage debug tokens**,
   and add the token. Treat it as a credential: do not commit it or share it.
   Restart the debug app, sign in, and call an authenticated Function such as
   `getProfile`. A successful callable response verifies the debug token is
   accepted; App Check request metrics may take time to update. Emulator runs
   skip App Check and do not validate this real-project path. Release builds
   use Play Integrity and require a properly registered Android app and
   signing certificate; do not ship a debug build or debug token.
7. Create a Cloud Firestore database. Client Firestore access is denied by
   default; account records are created only by trusted server code.
8. Install the Firebase CLI. Review and test the exact release source before
   deployment. From the repository root, when explicitly ready to deploy,
   run the following commands in order. Replace the project ID prompt with the
   real project ID; do not use `demo-hsk-data`.

   ```powershell
   $projectId = Read-Host "Enter the real Firebase project ID"
   if ([string]::IsNullOrWhiteSpace($projectId) -or $projectId -eq "demo-hsk-data") {
     throw "Enter the real Firebase project ID, not the emulator project."
   }

   firebase login
   if ($LASTEXITCODE -ne 0) { throw "Firebase login failed." }

   firebase use $projectId
   if ($LASTEXITCODE -ne 0) { throw "Could not select Firebase project $projectId." }
   firebase use

   npm --prefix functions run build
   if ($LASTEXITCODE -ne 0) { throw "Functions build failed." }
   npm --prefix functions run lint
   if ($LASTEXITCODE -ne 0) { throw "Functions lint failed." }
   npm --prefix functions test
   if ($LASTEXITCODE -ne 0) { throw "Functions tests failed." }

   firebase deploy --only firestore:rules,firestore:indexes --project $projectId
   if ($LASTEXITCODE -ne 0) { throw "Firestore rules/index deployment failed; do not continue." }
   ```

   Verify the deployed Firestore rules and indexes in Firebase Console before
   continuing. Confirm the `customerPasswordSignInLimits.expiresAt` TTL policy
   is enabled so hashed sign-in rate-limit records are automatically removed.
   Then deploy Functions:

   ```powershell
   firebase deploy --only functions --project $projectId
   if ($LASTEXITCODE -ne 0) { throw "Functions deployment failed." }
   ```

   The app also uses Cloud Storage for profile photos. After checking the
   Firestore and Functions deployment, deploy its owner-only rules separately:

   ```powershell
   firebase deploy --only storage --project $projectId
   if ($LASTEXITCODE -ne 0) { throw "Storage rules deployment failed." }
   ```

   Check callable exports under **Firebase Console > Build > Functions** in
   `us-central1`. The expected callables are `getPaymentSetupStatus`,
   `ensureAccountProfile`, `getWalletSummary`, `listTransactions`, `getCatalog`,
   `storeTransactionPin`, `registerFcmToken`, `unregisterFcmToken`,
   `updateNotificationPreferences`, `submitSupportReport`, `createPurchase`,
   `lookupRecipient`, `createTransfer`, `devCreditWallet`,
   `hasTransactionPinStored`, `verifyTransactionPin`, `changeTransactionPin`,
   `deleteAccount`, `getProfile`, and `updateProfile`. Also verify
   `reconcileProcessingTransactions` appears as a scheduled function and its
   five-minute job appears in **Google Cloud Console > Cloud Scheduler**.

   **Rollback:** For Firestore rules, restore the last known-good rules release
   in Firebase Console or restore the reviewed prior `firestore.rules` from
   version control and redeploy `firestore:rules`. For indexes, restore the
   previous `firestore.indexes.json` definition and deploy
   `firestore:indexes`; allow index builds/deletions to finish and verify their
   state in the Console. For Functions or Storage rules, restore the last
   known-good source/configuration from its release revision and redeploy the
   corresponding target (`functions` or `storage`). Keep the prior release
   revision available before deployment; do not assume a Firestore index
   rollback is immediate or that deleting an index completes instantly.

9. Store all VTpass, payment processor, and virtual-account credentials as
   Firebase Functions secrets. Never put provider secrets in Flutter, source
   control, or chat.
10. Implement and test the provider transaction lifecycle, idempotency,
    payment verification, signed webhooks, reversals, reconciliation, fraud
    controls, and applicable KYC/compliance requirements before launch.
11. Run on the phone with the production Firebase options:

   ```powershell
   flutter run -d 112173741I035382 --dart-define-from-file=firebase_options.local.json
   ```

## Manual real-phone smoke test

Run this only after the real Firebase project, Firestore database, Functions,
Firestore rules/indexes, Storage rules, and App Check debug token are prepared.
Use a debug build configured for the real project; do not set
`USE_FIREBASE_EMULATORS` or `SKIP_AUTH_FOR_DEV`. The Firebase Console must have
Phone Authentication enabled and the test phone number configured as an
allowed test number (with its configured test verification code). Do not use a
real person's phone number without their authorization.

From the repository root, install/run the debug app:

```powershell
flutter run -d <DEVICE_ID> --dart-define-from-file=lib/firebase_options.local.json
```

Checklist:

- [ ] Confirm the app connects to the real project, not an emulator. Use the
  Firebase Authentication, Firestore, and Functions consoles to verify that
  the signed-in account and callable requests appear under the intended
  project.
- [ ] Sign in with the Firebase test phone number and its configured test
  verification code. Expect the phone-verification flow to complete without
  sending a real SMS for a Firebase test number.
- [ ] For a new user, confirm the account-ready screen appears and **Continue**
  opens the signed-in app. `ensureAccountProfile` should provision the profile
  and zero-balance wallet on the server.
- [ ] Open **Profile > Security**, create a four-digit transaction PIN, and
  confirm the success message. Do not record or share the PIN.
- [ ] Open **Profile > Personal details**, edit an allowed field, save it, and
  confirm the saved value persists after leaving and reopening the screen.
- [ ] Check the wallet balance and confirm it remains unchanged during this
  smoke test. Wallet funding is not configured.
- [ ] If an active catalog item is available, open an airtime or data purchase,
  review it, enter the transaction PIN, and confirm the callable returns
  **“Service not available yet”**. Confirm no success receipt is shown and
  the wallet balance is unchanged. Repeat with a transfer if recipient test
  data is available.
- [ ] Verify in Functions logs or the callable response that
  `getPaymentSetupStatus` reports `transactionsEnabled: false` with the mock
  provider. Confirm no purchase/transfer debit, ledger entry, or transaction
  was created by the refused request.
- [ ] Sign out, then sign back in and verify the saved profile and PIN status
  remain available.

**Current UI behavior:** purchase forms and their review/PIN steps are not
pre-disabled by `getPaymentSetupStatus`. The server refuses the request after
PIN submission, before wallet mutation, with the message above. This checklist
verifies that server-side safety behavior; it does not claim the buttons
already show an unavailable state before the user enters the flow. If that
earlier visual block is required, it needs a separate client UI change.

Without Firebase and provider configuration, the app stays on its setup screen
and does not expose sample payment flows. To inspect the static UI during
development without initializing Firebase, run:

```powershell
flutter run --dart-define=SKIP_AUTH_FOR_DEV=true
```

This option is rejected outside debug builds. It does not enable authentication,
Firebase, or payment behavior.

To build a debug Android APK:

```powershell
flutter build apk --debug
```
