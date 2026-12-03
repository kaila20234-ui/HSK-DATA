# Staging load tests

## Run locally without staging credentials

Install k6 and Firebase CLI, then run a short smoke test against the local
Firebase Auth, Firestore, and Functions emulators:

```powershell
cd functions
npm run load-test:emulator -- --script read-load.js
npm run load-test:emulator -- --script money-load.js --users 10
npm run load-test:emulator -- --script paystack-webhook.js
```

The local mode uses only the `demo-hsk-data` emulator project, up to 10
temporary test users, a mock purchase provider, and non-production fake
secrets. It refuses to overwrite an existing `functions/.secret.local` and
removes the temporary override after the emulator exits. No Firebase project,
service-account credentials, registered App Check debug token, or real
provider credentials are needed. Local purchases use the emulator mock's
success test number `08012345678`, not the VTpass sandbox number. The
smoke-test mode uses short runs and does not apply the cloud latency thresholds;
emulator timings are not representative of deployed performance. It does
exercise the scripts' callable/webhook paths.

## Run against staging

These k6 scripts target a single staging Functions host and refuse any URL
other than `https://<FUNCTIONS_REGION>-<STAGING_PROJECT_ID>.cloudfunctions.net`.
They also reject a URL containing `PRODUCTION_PROJECT_ID`. Use a disposable
staging project with the VTpass sandbox provider; do not point them at a
production project or live provider.

Install k6 and authenticate the Firebase Admin SDK with staging-only
Application Default Credentials. Do not put credentials, the App Check debug
token, or the Paystack signing secret in a file or command-line argument.

Register a staging Android app's debug token in Firebase Console under
**Security > App Check > Apps > Manage debug tokens**. Keep the token private.
The provisioner exchanges `APP_CHECK_DEBUG_TOKEN` for a short-lived App Check
token and sends that token in the `X-Firebase-AppCheck` header. The raw debug
token is never sent as the callable App Check header.

Set these variables in the current shell:

```text
STAGING_PROJECT_ID
PRODUCTION_PROJECT_ID
FUNCTIONS_REGION
TARGET_BASE_URL=https://<FUNCTIONS_REGION>-<STAGING_PROJECT_ID>.cloudfunctions.net
FIREBASE_API_KEY
FIREBASE_APP_ID
APP_CHECK_DEBUG_TOKEN
```

The runner creates Firebase Auth users with the Admin SDK, exchanges custom
tokens for ID tokens, creates test profiles and funded wallets in staging,
and sets the test PIN through the authenticated callable. ID tokens are
served from a loopback-only, one-run in-memory broker; they are not saved to
disk or printed. Each seeded wallet starts with
`LOAD_TEST_STARTING_BALANCE_KOBO` (default 20,000 kobo). These fixture
balances are staging-only and are not backed by ledger entries; do not use
the seeded users for ordinary financial testing. The runner leaves test
accounts and transaction history in staging for inspection.

Ramp the wallet summary and transaction-list callables to 1,000 virtual users
over five minutes (hold at peak for one minute):

```powershell
$env:LOAD_TEST_SCRIPT = "read-load.js"
node .\load-test\provision-and-run.mjs --users 1000
```

Run 200 concurrent transfers followed by 200 VTpass sandbox airtime purchases,
using unique idempotency keys and PIN `2468`:

```powershell
$env:LOAD_TEST_SCRIPT = "money-load.js"
node .\load-test\provision-and-run.mjs --users 200
```

Purchases use the documented VTpass sandbox success phone `08011111111` and
cost 10,000 kobo each. Transfers are between the generated staging accounts.
The tests assert p95 under 1,500 ms for reads, p95 under 4,000 ms for
money-operation requests, and an error rate under 1%.

The webhook test signs an unknown-reference `charge.success` event with the
timestamped Paystack signature format. Unknown references are acknowledged
without calling Paystack or crediting a wallet:

```powershell
# Set this in the current shell using your approved secret-management workflow.
k6 run .\load-test\paystack-webhook.js
```

The webhook script uses 50 virtual users for one minute and enforces the same
staging URL guard. Do not paste the secret into a script, shell history, or
tracked file. Clear shell variables when finished.
