# HSK-DATA implementation and architecture

## 1. Purpose and current status

HSK-DATA is a Flutter application whose planned product covers airtime, mobile
data, bills, wallet activity, transfers, and support. The implemented
production-facing flow includes Firebase initialization, phone authentication,
server-side account provisioning, profile loading and edits, PIN security, and
account deletion.

Payment collection, airtime and bill fulfilment, bank transfers, transaction
history, and support integrations are not implemented. The server reports
payments as disabled, and Firestore denies all client-side reads and writes.
The authenticated shell is reachable after account provisioning; its balances,
plans, transactions, and service reviews remain static preview data and never
represent real accounts or payments. `SKIP_AUTH_FOR_DEV=true` is a separate
debug-only route for developing the shell without authentication.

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
│  ├─ getPaymentSetupStatus: authenticated status; payments disabled       │
│  └─ ensureAccountProfile: validates auth claims and provisions profile   │
│                     │                                                   │
│                     │ Firebase Admin SDK                                │
│                     ▼                                                   │
│               Cloud Firestore                                           │
│               ├─ users/{uid}                                            │
│               └─ accountNumbers/{number}                                │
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

`FIREBASE_PROJECT_ID` is read as a compile-time value and defaults to
`demo-hsk-data`. It is validated at startup and is used by both configured and
emulator Firebase options. When emulator mode is enabled without real Firebase
values, the options class uses placeholder app identifiers.
The emulator ports in `firebase.json` are Auth `9099`, Firestore `8080`, and
Functions `5001`; the emulator UI is `4000`. The README documents starting
these emulators and forwarding those ports to a USB device.

The Functions runtime is Node.js 22. Firebase deployment runs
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
                  ├─ no user ──> phone sign-in screen
                  └─ signed-in user
                      └─ ensureAccountProfile callable
                          ├─ error ──> account setup error screen
                          ├─ new account ──> welcome ── Continue ──> shell
                          └─ returning account ────────────────> shell
```

### Phone sign-in

`_PhoneSignInScreen` is a stateful widget. It validates the phone number using
an international `+`-prefixed format, requests an SMS code through
`FirebaseAuth.verifyPhoneNumber`, and then accepts a six-digit code. Firebase
Auth errors are shown in the screen. The verification callback can also sign
in automatically when Firebase completes phone verification on the device.

The screen uses Firebase Authentication's phone credential flow; it does not
implement a local password or store an authentication token itself. Emulator
SMS codes are generated by the Auth emulator and are not sent as real SMS.

### Profile provisioning

After `authStateChanges()` supplies a signed-in user,
`_AccountProvisioningScreen` calls the `ensureAccountProfile` HTTPS callable.
It checks the returned account number, phone number and first-account flag.
New accounts see a short welcome screen before continuing to `HskDataShell`;
returning accounts go directly to the shell. The shell loads the profile via
`getProfile` before showing Home. Provisioning errors offer retry.

The profile shown to the user includes a copyable HSK-DATA account identifier
and, for phone-authenticated accounts, the verified phone number. The
emulator-only Dev sign-in hides its generated placeholder number and labels the
welcome as a development test account. The UI explains that the account
identifier is not a bank-issued account and cannot receive a real bank
transfer.

## 6. Cloud Functions and Firestore data

`functions/src/index.ts` initializes the Firebase Admin SDK once and exports
callables for payment status, account provisioning/deletion, PIN setup/status/
verification, and profile retrieval/update:

### `getPaymentSetupStatus`

- Requires an authenticated Firebase user.
- Returns `transactionsEnabled: false`.
- Reports airtime/bill and payment collection providers as
  `not_configured`.
- Does not connect to a provider or initiate a payment.
- The Flutter client currently does not call this function; the disabled
  status is enforced in the function response and in the app's current UX.

### `ensureAccountProfile`

- Requires an authenticated user ID and normally a phone number in the verified
  Firebase Auth token. Only in the Functions emulator, a deterministic
  development placeholder is used when the token has no phone number.
- Uses the Admin SDK to access Firestore, so it can write despite the
  client-facing deny-all rules.
- Runs a Firestore transaction against `users/{uid}` and a candidate
  `accountNumbers/{accountNumber}` document.
- If the user profile already exists, validates that it has an account number,
  refreshes the phone number and `updatedAt`, and returns the existing number.
- Otherwise generates a random 10-digit candidate, checks that it is not
  reserved, then atomically creates both the reservation and user profile.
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
```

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
- `hasTransactionPinStored` reads PIN presence from the authenticated
  server-owned profile. Signed-in clients do not use local PIN data to
  authorize.

### `deleteAccount`

- Requires an authenticated user and recent authentication on the initial
  request.
- A Firestore transaction removes the profile, retires its account-number
  reservation and removes the UID from that reservation. It writes a pending
  Auth-deletion marker before calling Firebase Auth.
- If Auth deletion fails, a retry can use the marker to finish without
  repeating the recent-auth check. The marker is cleared when Auth deletion
  succeeds or the user is already absent.
- Audit writes are best-effort; failures are logged and do not undo deletion.

`firestore.rules` denies all reads and writes from mobile/web clients. No
transaction or payment collections are currently defined by the app or rules.
Any future client data access must be designed deliberately; do not loosen the
rules broadly to enable it.

## 7. App Check and trust boundaries

- Callable functions enable App Check enforcement unless the Functions
  emulator is active (`FUNCTIONS_EMULATOR !== "true"`).
- The client activates the Android debug App Check provider for configured
  debug runs, and Play Integrity for non-debug runs.
- In emulator mode, the app connects directly to local Firebase emulators and
  skips App Check activation.
- Authentication establishes the user identity. The server derives `uid` and
  phone number from the verified callable request rather than trusting those
  values supplied as arbitrary request fields.
- The Admin SDK is the only current Firestore write path. Firestore rules block
  direct client access.
- Signed-in transaction PINs are stored as salted scrypt hashes in
  `users/{uid}` and verified server-side with transactional attempt limits.
  Legacy salted SHA-256 records upgrade after a successful verification.
  Secure local storage is used only for the explicit no-Firebase preview path.
- Biometric preference and app-lock timeout settings are local device settings;
  they do not replace authentication or server authorization.
- Provider credentials are not part of the Flutter app. The README requires
  eventual provider secrets to be stored as Firebase Functions secrets.

App Check and authentication do not themselves make a future payment flow
safe. Production payments still require provider-side verification, signed
webhooks, idempotency, transaction-state handling, reversals, reconciliation,
fraud controls, and applicable KYC/compliance work.

## 8. UI implementation and the preview code

`HskDataApp` defines the Material 3 light and dark themes, follows system
brightness by default (with a saved System/Light/Dark override), and uses
`AuthGate` as its default home. `app_colors.dart`,
`app_text_styles.dart`, and `app_spacing.dart` define the shared tokens.
`app_widgets.dart` contains reusable UI components and reduced-motion-aware
animation helpers.

`HskDataShell` contains a four-tab Home, Activity, Wallet, and Profile
interface. It defines service tiles for airtime, data, electricity, TV,
transfers, and airtime-to-cash. Data bundles, balances, and transaction rows
are static in-memory sample values. Service forms validate basic inputs and
show a preview dialog stating that no payment will be made. Profile options
include callable-backed Personal Details and server-verified PIN security,
alongside local biometric and app-lock preferences.
Notifications and preferences are saved locally (in memory in debug preview
mode). Preferences apply the theme immediately, keep English selected while
listing future language options, and hide balances by default. Help & support
includes local FAQs, email-draft reporting, and placeholder contact and legal
screens; replace all placeholder values and text before release. Account
deletion uses the `deleteAccount` callable to remove the profile, retire the
account-number reservation, and delete the Firebase Auth user. These features
do not enable payment behavior.

The normal authenticated branch reaches `HskDataShell` after provisioning;
first-time accounts continue through a brief welcome. Developers can launch a
separate preview shell with
`--dart-define=SKIP_AUTH_FOR_DEV=true` in debug builds. Its static balances,
plans, and transaction rows are not fetched from Firebase and do not grant any
payment capabilities. Service forms preserve basic validation and show a
review sheet followed by an explicit preview that no payment will be made.

## 9. Implemented versus planned capabilities

| Capability | Current implementation |
| --- | --- |
| Flutter Android app shell and light/dark theme | Implemented; sample shell is debug-preview-only. |
| Firebase initialization and local emulator routing | Implemented; project ID is a validated compile-time `FIREBASE_PROJECT_ID` (default `demo-hsk-data`). |
| Phone authentication | Implemented through Firebase Auth. |
| Account profile creation/retrieval | Implemented as authenticated callables; account-number allocation uses a Firestore transaction. |
| Personal profile edits | Implemented through authenticated, App Check-enforced Admin SDK callables with server-side field validation. |
| Transaction PIN | Server-side scrypt verification with a 15-minute lock after five failed attempts; successful legacy SHA-256 verification upgrades the hash. Preview PIN data remains local. |
| Biometric unlock and app-lock timeout | Local device settings with biometric availability fallback; not server authorization. |
| Theme, language, and balance preferences | Theme and balance visibility apply locally; English is current, future languages are listed but not translated. |
| Account deletion | Implemented with recent-auth checks, retryable Auth deletion, account-number retirement, profile removal and best-effort audit logging. |
| Help, legal and report flows | Local FAQs and app version; support contacts/legal content are placeholders and reports only prepare an email draft. |
| Client Firestore access | Denied by rules; no app-side Firestore reads/writes. |
| App Check | Configured for Android; callable enforcement is skipped in emulator mode. |
| Payment setup status | Callable returns disabled/not configured; no payment is initiated. |
| Airtime, data, electricity and TV fulfilment | Not integrated. UI preview data is static and preview-only. |
| Wallet balance and transaction history | No live data model or backend; preview values are static. |
| Bank transfer / virtual account | Not integrated; generated number is only an internal identifier. |
| Provider webhooks, reconciliation, refunds/reversals | Not implemented. |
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
preview-only service forms, and selected security screens. Cloud Functions
provide `build`, `lint`, and serial Node unit tests under `functions/test/`.

For production preparation, follow the provider and Firebase prerequisites in
`README.md`. In particular, deploy `firestore.rules` and Functions only after
configuring the real Firebase project, and keep payment-provider credentials
on the server.

## 11. Current design limitations and next architectural steps

Before the app can handle real value, the implementation needs, at minimum:

1. Environment-specific Firebase credentials and production App Check
   configuration.
2. Server-backed wallet, ledger, transaction, and provider integrations; the
   current payment service forms remain preview-only.
3. A server-side transaction model with explicit pending, successful, failed,
   and reversal states and idempotent request handling.
4. Provider adapters implemented only in trusted server code, with secrets
   stored in Firebase Functions secrets.
5. Verified payment callbacks/webhooks and a reconciliation process.
6. Emulator-backed integration tests for authentication, account-deletion
   retries, transaction idempotency, provider failures, and webhook
   verification.

These are future requirements, not behavior currently provided by the
repository.
