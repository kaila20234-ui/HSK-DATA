# HSK-DATA implementation and architecture

## 1. Purpose and current status

HSK-DATA is a Flutter application for airtime, mobile data, bills, wallet
activity, internal transfers, and support. The authenticated flow uses Firebase
callables for profile, wallet, catalog, transaction, PIN, and account-deletion
operations. Firestore denies all client-side reads and writes.

A server-owned wallet and ledger are implemented with a deterministic mock
provider by default. The mock provider is for development and does not fulfil
real airtime or bills, collect funds, or represent real money. Payment
collection, production provider integration, bank transfers, and support
integrations are not implemented. `SKIP_AUTH_FOR_DEV=true` is a separate
debug-only route for developing the shell without authentication; its sample
data is not used by authenticated screens.

## 2. High-level architecture

```text
┌───────────────────────────────────────────────────────────────┐
│ Flutter application                                           │
│                                                               │
│ main.dart                                                     │
│  ├─ Bootstrap/configuration                                   │
│  ├─ AuthGate ── Firebase Auth phone verification              │    │
│  ├─ Account provisioning ── callable Functions request ───────┼────┤
│  ├─ First-time welcome ── Continue ──> HskDataShell            │    │
│  ├─ Returning accounts ──────────────> HskDataShell            │    │
│  └─ Theme, shared widgets, and screens in lib/theme,           │    │
│     lib/widgets, and lib/screens                               │    │
│                                                               │    │
│ HskDataShell (authenticated shell; service/payment data preview)│    │
└───────────────────────────────────────────────────────────────┘    │
                                                                     │ HTTPS
┌────────────────────────────────────────────────────────────────────▼───┐
│ Firebase Cloud Functions (Node.js 22, TypeScript)                       │
│  ├─ wallet/catalog/transaction callables; mock provider by default        │
│  ├─ reconciliation schedule; emulator-only test funding                  │
│  └─ profile, PIN, and account-deletion callables                          │
│                     │                                                   │
│                     │ Firebase Admin SDK                                │
│                     ▼                                                   │
│               Cloud Firestore                                           │
│               ├─ users/{uid}                                            │
│               └─ accountNumbers/{number}                                │
│               └─ wallets/{uid}                                          │
└─────────────────────────────────────────────────────────────────────────┘

Other planned but not connected systems: payment processor, airtime/bill
provider, and licensed virtual-account/banking provider.
```

The Flutter client uses Firebase SDK plugins for authentication and callable
Functions. The backend uses the Firebase Admin SDK for privileged Firestore
operations. There is no client-side Firestore repository or payment-provider
client in the current implementation.

## 3. Repository layout

| Path | Responsibility |
| --- | --- |
| `lib/main.dart` | Dart library and app bootstrap; declares the app's parts and initializes Firebase when configured. |
| `lib/theme/` | Centralized color, typography, spacing, motion, light/dark theme tokens. |
| `lib/widgets/app_widgets.dart` | Shared service, balance, transaction, card, button, shimmer, and animation widgets. |
| `lib/screens/` | Authentication, account-ready, tab shell, Home, Activity, Wallet, Profile, and service-form screens. |
| `lib/firebase_options.dart` | Compile-time Firebase configuration and emulator selection. |
| `functions/src/index.ts` | Callable Cloud Functions and server-side account setup. |
| `functions/src/data-pricing.ts` | Validates regular/special data prices and selects the effective server-side price. |
| `functions/src/customer-password.ts` | Validates customer phone and six-digit sign-in PIN input, with legacy password compatibility, and creates/verifies salted scrypt hashes. |
| `lib/admin_main.dart` and `lib/admin/` | Separate Flutter web admin portal entry point and interface. |
| `functions/src/wallet-model.ts` | Shared server-side wallet, ledger, transaction, and catalog record types. |
| `functions/src/transaction-idempotency.ts` | Stable per-user idempotency document IDs. |
| `functions/src/limits.ts` | Central per-transaction, daily, and per-minute purchase limits. |
| `functions/scripts/seed-catalog.cjs` | Seeds sample airtime, data, electricity, and TV catalog records into the Firestore emulator. |
| `functions/package.json` | Functions dependencies, Node version, build and lint scripts. |
| `functions/tsconfig.json` | Strict TypeScript configuration; compiles `src` to `lib`. |
| `firebase.json` | Firebase emulator ports, Firestore rules path, Functions source/runtime, and predeploy build. |
| `firestore.rules` | Denies all client Firestore reads and writes. |
| `firebase_options.example.json` | Template for Dart compile-time Firebase values; it contains placeholders, not credentials. |
| `test/widget_test.dart` | Verifies the unconfigured startup, debug preview route, and non-payment service-preview flow. |
| `android/app/src/main/AndroidManifest.xml` | Android launcher activity and application label. |
| `pubspec.yaml` | Flutter/Dart package metadata and Firebase/Flutter dependencies. |

The Flutter implementation is divided into theme, shared-widget, and screen
parts. `main.dart` remains the library entry point and bootstrap. There are no
separate domain, data-access, or state-management packages; widget state and
Firebase SDK calls are used directly.

## 4. Application startup and configuration

`main()` in `lib/main.dart` performs the following steps:

1. Calls `WidgetsFlutterBinding.ensureInitialized()` before using plugins.
2. Rejects Firebase emulator mode outside a Flutter debug build.
3. Initializes Firebase only if Firebase values are configured or emulator
   mode is enabled.
4. In debug emulator mode, points Auth, Firestore, and Functions at the
   configured emulator host and ports.
5. Otherwise activates Firebase App Check: the Android debug provider in
   debug builds and Play Integrity in non-debug builds.
6. Starts `HskDataApp`, passing whether Firebase initialization succeeded and
   whether the debug-only authentication bypass was requested.

If neither Firebase configuration nor emulator mode is supplied, startup does
not attempt Firebase initialization. `AuthGate` then renders the Firebase
setup screen rather than a signed-out Firebase flow.

`SKIP_AUTH_FOR_DEV=true` is a separate compile-time option. In a debug build it
skips Firebase initialization and shows `HskDataShell`; in a non-debug build it
throws `StateError`. The default remains the normal `AuthGate` flow.

### Firebase configuration values

`lib/firebase_options.dart` reads `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, and
`FIREBASE_MESSAGING_SENDER_ID` from Dart compile-time environment values.
Emulator mode is controlled by `USE_FIREBASE_EMULATORS`; the host is
`FIREBASE_EMULATOR_HOST`, defaulting to `10.0.2.2` for an Android Studio
emulator. For a USB-connected Android device using ADB reverse, the README
uses `127.0.0.1`.

`FIREBASE_PROJECT_ID` and `FIREBASE_STORAGE_BUCKET` are read as compile-time
values and have no real-mode defaults. Supply all values through
`--dart-define-from-file=lib/firebase_options.local.json` or individual
`--dart-define` flags; the local file and `.firebaserc` are Git-ignored. The
project ID is validated when supplied. The `demo-hsk-data` project and bucket
are fallback values only in explicit emulator mode, which also uses placeholder
app identifiers. The README contains the real-mode `flutter run` and release
APK build commands.
The emulator ports in `firebase.json` are Auth `9099`, Firestore `8080`, and
Functions `5001`; the emulator UI is `4000`. The README documents starting
these emulators and forwarding those ports to a USB device.

All Functions v2 exports inherit the single global region `us-central1` set in
`functions/src/index.ts`. The `reconcileProcessingTransactions` schedule runs
every five minutes in that region. Deploying it creates its Cloud Scheduler job
and requires the project's Cloud Scheduler API and billing-enabled Firebase
plan; this repository does not include a deployed-job verification.

The Functions runtime is Node.js 22, set in both `firebase.json` and
`functions/package.json`. The current mock setup requires no secrets. Its only
optional provider setting is `WALLET_PROVIDER`, which defaults to `mock`;
mock payments and transfers are rejected outside the emulator, and no live
provider adapter is implemented. `FUNCTIONS_EMULATOR` is supplied by the
Functions runtime and is not a deploy-time setting to configure manually.
Firebase deployment runs
`npm --prefix functions run build` as a predeploy step. TypeScript is compiled
from `functions/src` into `functions/lib`.

## 5. Authentication and account setup flow

The active app flow is:

```text
main()
  └─ HskDataApp
      └─ AuthGate
          ├─ Firebase not initialized ──> setup checklist
          └─ Firebase initialized
              └─ authStateChanges()
                  ├─ waiting ──> loading screen
                  ├─ error ──> authentication error screen
                      ├─ no user ──> phone/PIN sign-in or verified-phone recovery
                  └─ signed-in user
                      └─ ensureAccountProfile callable
                              ├─ no sign-in PIN or verified-phone recovery ──> set PIN
                              ├─ error ──> account setup error screen
                              ├─ new account ──> welcome ── Continue ──> shell
                              └─ returning account ────────────────> shell
```

### Phone sign-in

`_PhoneSignInScreen` offers phone/PIN sign-in for returning customers and
phone verification by SMS for account creation or PIN recovery. Phone
verification uses `FirebaseAuth.verifyPhoneNumber` and accepts a six-digit
code; Firebase can also complete verification automatically on supported
devices. A successful phone verification is the proof of ownership required
to create or reset the sign-in PIN.

The six-digit customer sign-in PIN is stored server-side as a salted scrypt
hash in `customerCredentials/{uid}`. It is never stored in Firebase Auth or
the Flutter app. Existing password records remain usable until the customer
resets them to a PIN. `signInWithCustomerPassword` checks the phone/credential
pair, locks the credential after five failed attempts for 15 minutes, and
returns a Firebase custom token on success. Per-account/IP and per-IP limits
also apply. A verified-phone session must set or reset the PIN, then exchanges
to a custom-token session. Firebase Auth persistence keeps that session signed
in across app restarts, so ordinary returns do not send an SMS. PIN recovery
requires phone verification again. Emulator SMS codes are not real SMS
messages.

### Profile provisioning

After `authStateChanges()` supplies a signed-in user,
`_AccountProvisioningScreen` calls the `ensureAccountProfile` HTTPS callable.
It checks the returned account number, phone number and first-account flag.
It then checks `customerPasswordStatus`. New phone-authenticated accounts must
set a sign-in PIN before continuing. A verified-phone recovery session must set
a new PIN; the server returns a custom token so the app switches back to
PIN sign-in without another SMS. Returning PIN sessions go directly to the
shell. New accounts see a short welcome screen before continuing to
`HskDataShell`. The shell loads the profile via `getProfile` before showing
Home. Provisioning errors offer retry.

The profile shown to the user includes a copyable HSK-DATA account identifier
and, for phone-authenticated accounts, the verified phone number. The
emulator-only Dev sign-in hides its generated placeholder number and labels the
welcome as a development test account. The UI explains that the account
identifier is not a bank-issued account and cannot receive a real bank
transfer.

## 6. Cloud Functions and Firestore data

`functions/src/index.ts` initializes the Firebase Admin SDK once and exports
callables for payment status, account provisioning/deletion, PIN setup/status/
verification, profile retrieval/update, wallet/catalog reads, purchases,
internal transfers, recipient lookup, and emulator-only test funding.

### `getPaymentSetupStatus`

- Requires an authenticated Firebase user.
- Identifies the configured airtime/bill adapter (`WALLET_PROVIDER`, default
  `mock`). The mock adapter is enabled only in the Functions emulator.
- Reports payment collection as `not_configured`. The mock provider never
  collects funds or fulfils a real service.
- In the emulator, reports mock wallet transactions as enabled while
  clarifying that they do not move real money. Outside the emulator with the
  mock adapter, it reports transactions unavailable and explains that service
  is not available yet.

`createPurchase` rejects mock-provider service fulfillment outside the
Functions emulator before verifying a PIN or mutating a wallet. Internal
HSK-DATA transfers are first-party ledger movements and do not use the service
provider adapter; they remain callable in production with authentication,
App Check, PIN verification, and funded wallet balances. They do not send
money to a bank. No production wallet-funding method is currently implemented,
so real users cannot yet add funds through the app.

### `ensureAccountProfile`

- Requires an authenticated user ID and normally a phone number in the verified
  Firebase Auth token. Only in the Functions emulator, a deterministic
  development placeholder is used when the token has no phone number.
- Uses the Admin SDK to access Firestore, so it can write despite the
  client-facing deny-all rules.
- Runs a Firestore transaction against `users/{uid}` and a candidate
  `accountNumbers/{accountNumber}` document.
- If the user profile already exists, validates that it has an account number,
  refreshes the phone number and `updatedAt`, lazily creating its zero-balance
  wallet if missing, and returns the existing number.
- Otherwise generates a random 10-digit candidate, checks that it is not
  reserved, then atomically creates the reservation, user profile, and
  zero-balance wallet.
- Tries up to ten candidate numbers. A missing account number on an existing
  profile results in a `data-loss` error; exhausting candidates results in a
  `resource-exhausted` error.

Current Firestore document shapes written by this function:

```text
users/{uid}
  phoneNumber: string
  accountNumber: string
  createdAt: server timestamp
  updatedAt: server timestamp

accountNumbers/{accountNumber}
  uid: string
  createdAt: server timestamp

wallets/{uid}
  balanceKobo: 0
  currency: "NGN"
  updatedAt: server timestamp
```

Wallet balances are represented as safe integer kobo values. The server model
also defines append-only ledger entry fields, transaction states and fields,
active catalog item fields, and a deterministic SHA-256 document ID for each
`(uid, idempotencyKey)` pair. Purchase ceilings and rate limits are centralized
in `functions/src/limits.ts`.

### Wallet and transaction callables

- `getWalletSummary`, `listTransactions`, and `getCatalog` require
  authentication and return only the caller's wallet and transactions or active
  catalog items. Catalog and transaction records are accessed through the Admin
  SDK; client Firestore rules remain deny-all.
- Data catalog items use `priceKobo` as the regular price and an optional
  `specialPriceKobo` as the shared special-account price. `getCatalog` returns
  the price appropriate to the signed-in user's `users/{uid}.isSpecialAccount`
  status. It does not disclose the unused price to the customer.
- `createPurchase` accepts service details, an idempotency key, and a PIN.
  Data and bill prices are loaded from an active catalog item on the server.
  For data plans, the purchase transaction also reads the user's
  special-account status and charges the matching price. Typed airtime
  requests instead provide an amount in kobo; the server enforces the ₦100 to
  ₦100,000 range and charges that exact amount. The charged price and whether a
  data special price was applied are stored in the transaction, so future
  edits do not change its history. A Firestore transaction atomically checks
  limits and idempotency, debits the wallet, and writes a debit ledger record
  plus a `processing` transaction. The provider is called only after that
  transaction commits. Confirmed failures refund through a second
  wallet/ledger transaction; ambiguous outcomes remain processing.
- `getAdminDataPlans`, `listAdminUsers`, `searchAdminUsers`,
  `updateDataPlanPricing`, and `setSpecialAccountStatus` require a Firebase
  Auth custom claim `admin: true`. They expose data-plan prices and user
  account status to staff, allow exact regular/shared-special prices, and
  toggle a user's special-account status. Price values are positive whole
  kobo; a special price cannot exceed the regular price. Each change and its
  before/after values are written to `auditEvents` in the same Firestore
  transaction as the update. The trusted `functions/scripts/set-admin-claim.cjs`
  operator script grants or revokes the initial claim; no client or callable
  can self-assign administrator access.
- `lib/admin_main.dart` is a separate Flutter web entry point. It requires a
  Firebase Web app ID and App Check reCAPTCHA v3 site key in production, uses
  SMTP-delivered email OTP for verified administrator accounts, refreshes the
  signed-in user's token to check `admin: true`, and calls only the admin
  callables. OTP codes are short-lived, attempt-limited, rate-limited per
  administrator, and stored as keyed hashes. The SMTP and hash secrets are
  only bound to the backend callables. It provides data-plan price
  editing and a paginated user list with exact phone/UID lookup and special
  account controls. Firebase Web/App Check settings must be configured before
  production sign-in.
- Provider adapters implement airtime, data, bill payments, and status checks.
  The deterministic mock succeeds normally, fails for destinations ending in
  `0000`, and remains pending for destinations ending in `9999`.
- `reconcileProcessingTransactions` runs every five minutes. It checks
  processing transactions older than two minutes, refunds confirmed failures
  once, and moves unknown outcomes older than 24 hours to `needs_review` with
  an admin alert record.
- `lookupRecipient` returns only a masked account name. `createTransfer`
  verifies the PIN and atomically debits/credits both wallets with two ledger
  entries and one idempotent transfer record. This is an internal HSK-DATA
  transfer, not an external bank payout.
- `devCreditWallet` is DEV ONLY and refuses to run outside the Functions
  emulator. It credits a fixed ₦1,000 amount with a wallet-funding transaction
  and ledger entry; the client cannot choose the credited amount.
- Per-transaction, per-UTC-day, and per-minute limits are configured in
  `functions/src/limits.ts`. Account deletion is blocked while the wallet has a
  positive balance or a transaction is processing. Ledger and transaction
  records are retained.

The emulator catalog seed is run from a second PowerShell window while the
Firestore emulator is running:

```powershell
$env:FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080"
$env:GCLOUD_PROJECT = "demo-hsk-data"
npm --prefix functions run seed:catalog
```

The seeder refuses to run without `FIRESTORE_EMULATOR_HOST`.

### `getProfile` and `updateProfile`

- Both require the verified Firebase Auth context and use its `uid`; App Check
  enforcement follows the same emulator-aware policy as the other callables.
- `getProfile` returns only the profile fields needed by the app. The phone
  number comes from the verified Auth token, and the account number comes from
  the server-owned user document.
- `updateProfile` accepts only `fullName`, `email`, `dateOfBirth`, `gender`, and
  `address`. It validates types, lengths, formats, and allowed characters on
  the server, rejects unsupported keys, and updates only those editable fields
  plus `updatedAt`.
- Phone number and account number are never accepted for profile updates.
- Flutter preview mode uses an in-memory profile repository instead of making
  callable requests. Production profile changes go through these callables;
  Firestore client access remains denied by the rules.

The editable profile fields are stored on `users/{uid}` alongside the account
identifiers provisioned by `ensureAccountProfile`.

### Transaction PIN callables

- `storeTransactionPin` stores a randomly salted scrypt hash with version
  `scrypt-v1` in `users/{uid}`.
- `verifyTransactionPin` checks the PIN and updates failure/lock state in one
  Firestore transaction. Five incorrect attempts lock verification for 15
  minutes; lockout errors include the remaining time. A successful check clears
  the counter and lock. Existing version `v1` SHA-256 records remain accepted
  and upgrade to scrypt after a successful check.
- PIN creation/change, successful legacy-hash upgrade, and failed-PIN lockout
  events are appended to the server-only `auditEvents` collection in the same
  Firestore transaction as the corresponding PIN state update.
- `hasTransactionPinStored` reads PIN presence from the authenticated
  server-owned profile. Signed-in clients do not use local PIN data to
  authorize.

### Security audit events

- `auditEvents` is written only through the Admin SDK; deny-all Firestore rules
  prevent client reads and writes.
- PIN changes/lockouts and profile changes are audited atomically with their
  successful state changes. Account deletion is audited after Firebase Auth
  confirms deletion; audit-write failures are logged and do not reverse a
  completed Auth deletion.
- Records contain only `event`, `result`, and a server-generated `timestamp`.
  They do not contain names, email addresses, phone numbers, PINs, or profile
  field values.

### `deleteAccount`

- Requires an authenticated user and recent authentication on the initial
  request.
- Blocks deletion if the wallet has a positive balance or a transaction is
  processing. Financial ledger and transaction records are never deleted.
- A Firestore transaction removes the profile, retires its account-number
  reservation and removes the UID from that reservation. It writes a pending
  Auth-deletion marker before calling Firebase Auth.
- If Auth deletion fails, a retry can use the marker to finish without
  repeating the recent-auth check. The marker is cleared when Auth deletion
  succeeds or the user is already absent.
- The account-deletion audit write is best-effort after Auth deletion; failures
  are logged and do not undo deletion.

`firestore.rules` denies all reads and writes from mobile/web clients. No
wallet, ledger, transaction, or catalog collection is readable or writable by
mobile/web clients. Any future client data access must be designed deliberately;
do not loosen the rules broadly to enable it.

## 7. App Check and trust boundaries

- Callable functions enable App Check enforcement unless the Functions
  emulator is active (`FUNCTIONS_EMULATOR !== "true"`).
- The client activates the Android debug App Check provider for configured
  debug runs, and Play Integrity for non-debug runs.
- In emulator mode, the app connects directly to local Firebase emulators and
  skips App Check activation.
- For real-project debug testing, register the Android debug token shown in
  the Android logs under Firebase Console > App Check > Android app > Manage
  debug tokens. Never commit or distribute that token. Production release
  builds use Play Integrity; the README documents the verification steps.
- Authentication establishes the user identity. The server derives `uid` and
  phone number from the verified callable request rather than trusting those
  values supplied as arbitrary request fields.
- The Admin SDK is the only current Firestore write path. Firestore rules block
  direct client access.
- Signed-in transaction PINs are stored as salted scrypt hashes in
  `users/{uid}` and verified server-side with transactional attempt limits.
  Legacy salted SHA-256 records upgrade after a successful verification.
  Secure local storage is used only for the explicit no-Firebase preview path.
- Customer sign-in PIN attempts lock the credential after five failures for
  15 minutes and are also rate-limited per account/source-IP and source-IP
  window. The Firestore `expiresAt` TTL policy cleans up hashed rate-limit
  records; deploy the field override in `firestore.indexes.json`.
- Biometric preference and app-lock timeout settings are local device settings;
  they do not replace authentication or server authorization.
- Provider credentials are not part of the Flutter app. The README requires
  eventual provider secrets to be stored as Firebase Functions secrets.

App Check and authentication do not themselves make a production payment flow
safe. Real payments still require provider-side verification, signed webhooks,
reversals, production alerting, fraud controls, and applicable KYC/compliance
work.

## 8. UI implementation and the preview code

`HskDataApp` defines the Material 3 light and dark themes, follows system
brightness by default (with a saved System/Light/Dark override), and uses
`AuthGate` as its default home. `app_colors.dart`,
`app_text_styles.dart`, and `app_spacing.dart` define the shared tokens.
`app_widgets.dart` contains reusable UI components and reduced-motion-aware
animation helpers.

`HskDataShell` contains a four-tab Home, Activity, Wallet, and Profile
interface. It defines service tiles for airtime, data, electricity, TV,
transfers, and airtime-to-cash. Authenticated Home, Activity, Wallet, and
service-plan screens use callable-backed wallet, transaction, and catalog
data. Static balances, plans, transaction rows, and preview dialogs are
limited to the explicit development preview. Profile options include
callable-backed Personal Details and server-verified PIN security, alongside
local biometric and app-lock preferences.
Notifications and preferences are saved locally (in memory in debug preview
mode). Preferences apply the theme immediately, keep English selected while
listing future language options, and hide balances by default. Help & support
includes local FAQs, email-draft reporting, and placeholder contact and legal
screens; replace all placeholder values and text before release. Account
deletion uses the `deleteAccount` callable to remove the profile, retire the
account-number reservation, and delete the Firebase Auth user. Transactions in the authenticated app use the server-side mock provider until
a real provider and payment-collection integration are configured.

The normal authenticated branch reaches `HskDataShell` after provisioning;
first-time accounts continue through a brief welcome. Developers can launch a
separate preview shell with
`--dart-define=SKIP_AUTH_FOR_DEV=true` in debug builds. Its static balances,
plans, and transaction rows are not fetched from Firebase and do not grant any
payment capabilities. Authenticated service forms submit callable-backed
requests; preview forms show a review sheet followed by an explicit preview
that no payment will be made.

## 9. Implemented versus planned capabilities

| Capability | Current implementation |
| --- | --- |
| Flutter Android app shell and light/dark theme | Implemented; sample shell is debug-preview-only. |
| Firebase initialization and local emulator routing | Implemented; real project ID and bucket must be supplied at compile time, with demo defaults only in emulator mode. |
| Customer authentication | Phone verification for registration/recovery; six-digit PIN for new returning sign-ins. Existing passwords remain accepted until reset. Credentials are salted scrypt hashes stored server-side; five failed logins trigger a 15-minute lockout. |
| Account profile creation/retrieval | Implemented as authenticated callables; account-number allocation uses a Firestore transaction. |
| Personal profile edits | Implemented through authenticated, App Check-enforced Admin SDK callables with server-side field validation. |
| Transaction PIN | Server-side scrypt verification with a 15-minute lock after five failed attempts; successful legacy SHA-256 verification upgrades the hash. Preview PIN data remains local. |
| Biometric unlock and app-lock timeout | Local device settings with biometric availability fallback; not server authorization. |
| Theme, language, and balance preferences | Theme and balance visibility apply locally; English is current, future languages are listed but not translated. |
| Account deletion | Implemented with recent-auth checks, retryable Auth deletion, wallet/pending-transaction guards, account-number retirement, profile removal and best-effort audit logging. |
| Help, legal and report flows | Local FAQs and app version; support contacts/legal content are placeholders and reports only prepare an email draft. |
| Client Firestore access | Denied by rules; no app-side Firestore reads/writes. |
| App Check | Configured for Android; callable enforcement is skipped in emulator mode. |
| Payment setup status | Callable reports mock wallet fulfilment only in the emulator; in production, the mock adapter is refused and payment collection remains unconfigured. |
| Airtime, data, electricity and TV | Airtime supports server-validated custom amounts from ₦100 to ₦100,000; data and bill purchases use active catalog prices. The mock adapter is emulator-only and real fulfilment requires a configured live adapter. |
| Admin data pricing and special accounts | Flutter web portal and admin-claim-protected backend callables support regular/shared-special data prices and special-account controls with audit records; Firebase Web/App Check production configuration is deployment-specific. |
| Wallet and ledger | Callable reads, integer-kobo wallet mutations, append-only ledger entries, server-side PIN checks, and transaction limits are implemented. |
| Transactions | Internal transfers are callable atomic ledger movements. Airtime/data/bill purchases remain emulator-mock-only; provider failures refund once and unresolved requests are reconciled. |
| Bank transfer / virtual account | Not integrated; bank transfer remains unavailable and account numbers are internal identifiers. |
| Real payment collection and provider webhooks | Not implemented; required before handling real funds or production fulfilment. |
| Support chat | Placeholder dialog only in the preview UI. |

## 10. Build, run, and verification

The README contains the full PowerShell commands for Android setup, emulator
startup, ADB reverse, and APK builds. The typical local setup is:

```powershell
flutter pub get
flutter test
flutter run -d <device-id>
```

For local backend testing, start the Auth, Firestore, and Functions emulators
and run with `USE_FIREBASE_EMULATORS=true` plus the appropriate
`FIREBASE_EMULATOR_HOST`. The emulator project is `demo-hsk-data`.

The automated Flutter tests are in `test/`; they cover startup, profile updates,
preview-only service forms, and selected security screens. Cloud Functions provide `build`, `lint`, serial Node unit tests, and an
emulator-only wallet integration suite under `functions/test/`. Run the latter
with `$env:RUN_WALLET_EMULATOR_TESTS = "true"; npm --prefix functions run test:emulator`.

For production preparation, follow the provider and Firebase prerequisites in
`README.md`. In particular, deploy `firestore.rules` and Functions only after
configuring the real Firebase project, and keep payment-provider credentials
on the server.

## 11. Current design limitations and next architectural steps

Before the app can handle real value, the implementation needs, at minimum:

1. Production Firebase credentials, production App Check, and deployment
   configuration.
2. Replace or extend the mock adapter with a vetted provider integration and
   server-only secrets; validate provider responses before enabling fulfilment.
3. Implement payment collection and verified payment callbacks/webhooks before
   accepting real wallet funding.
4. Add operational alerting, reconciliation monitoring, reversals, fraud
   controls, and applicable KYC/compliance work.
5. Continue emulator-backed and production-like testing, including deletion
   retries, idempotency, provider ambiguity, and concurrent wallet operations.

These are future requirements, not behavior currently provided by the
repository.
