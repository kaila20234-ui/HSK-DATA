# HSK-DATA Logic Review

**Review scope:** Read-only review of the project source and configuration. No application or backend code was changed for the review. The workspace has no `.git` metadata, so tracked/committed status could not be checked.

## 1. APP FLOW

### Startup sequence

`main()` in [`lib/main.dart`](./lib/main.dart) initializes Flutter and reads the startup flags declared in [`lib/firebase_options.dart`](./lib/firebase_options.dart):

- `USE_FIREBASE_EMULATORS` defaults to `false`.
- `FIREBASE_EMULATOR_HOST` defaults to `10.0.2.2`.
- `SKIP_AUTH_FOR_DEV` defaults to `false`.
- Either debug-only flag is rejected outside a debug build.
- If skip-auth is off and Firebase options are configured or the emulator flag is enabled, Firebase is initialized.
  - With the emulator flag in a debug build, Auth, Firestore, and Functions connect to ports `9099`, `8080`, and `5001`.
  - Otherwise, App Check is activated; debug builds use the Android debug provider and release builds use Play Integrity.
- If skip-auth is on, Firebase initialization is skipped, even if the emulator flag is also on.

Firebase options read `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, and `FIREBASE_MESSAGING_SENDER_ID`. **The project ID is hardcoded to `demo-hsk-data`** in `lib/firebase_options.dart`; the `FIREBASE_PROJECT_ID` value in `firebase_options.example.json` is not read by that file. Supplying another app's keys therefore does not change the project ID.

`HskDataApp` chooses the initial screen as follows:

| Condition | Initial screen |
|---|---|
| Debug and `SKIP_AUTH_FOR_DEV=true` | `HskDataShell(isPreview: true)` |
| Firebase not configured | `_FirebaseSetupScreen` |
| Firebase configured | `AuthGate` |

### Navigation map

```text
main()
├─ debug + SKIP_AUTH_FOR_DEV=true
│  └─ HskDataShell preview
│     ├─ Home
│     │  ├─ Airtime / Transfer / Electricity / TV / Airtime to cash → service sheet
│     │  ├─ Data → data-plan screen → service sheet
│     │  └─ Add money / Send money → service sheet
│     ├─ Activity → transaction details sheet
│     ├─ Wallet → Add money / Withdraw service sheets
│     └─ Profile
│        ├─ Personal details
│        ├─ Security → PIN setup/change
│        ├─ Notifications
│        ├─ Preferences → delete-account confirmation
│        └─ Help & support → report form and legal placeholder screens
└─ normal Firebase flow
   └─ AuthGate
      ├─ auth loading → loading screen
      ├─ signed out → phone sign-in → OTP
      └─ signed in → _AccountProvisioningScreen
         ├─ callable failure → _AuthErrorScreen
         └─ callable success → _AccountReadyScreen
```

`AuthGate` and phone/OTP screens are in `lib/screens/auth.dart`; provisioning and the completion screen are in `lib/screens/account_ready.dart`. The app shell is currently constructed from the app setup only when `skipAuthForDev` is true. **There is no route from `_AccountReadyScreen` to `HskDataShell` in the normal authenticated flow.** The shell tabs and their child screens are consequently reachable only through the debug skip-auth route in the current startup flow.

## 2. AUTH AND ACCOUNT

`_PhoneSignInScreen` in `lib/screens/auth.dart` uses Firebase Phone Auth.

- Phone validation uses `r'^\+[1-9]\d{7,14}$'`. The displayed example includes spaces (`+234 801 234 5678`), which the validator rejects.
- `_sendCode` calls `verifyPhoneNumber`, passes a resend token when available, handles automatic verification, and configures a 60-second Firebase Auth timeout.
- `_startResendTimer` imposes a client-side 30-second resend cooldown.
- OTP input is six digits. `_verifyCode` creates a `PhoneAuthCredential` and signs in.
- Firebase Auth exceptions are displayed in the UI. The phone-send and credential methods do not explicitly handle every generic platform exception.

After sign-in, `_AccountProvisioningScreen._createOrLoadProfile` calls the `ensureAccountProfile` callable. Failure or an invalid response displays `_AuthErrorScreen`; it offers sign-out but no retry. Success displays `_AccountReadyScreen` and does **not** continue to Home.

### Emulator setup and limits

`firebase.json` configures Auth `9099`, Firestore `8080`, Functions `5001`, and the emulator UI `4000`. `README.md` documents starting:

```powershell
firebase emulators:start --project demo-hsk-data --only auth,firestore,functions
```

Run the app with `--dart-define=USE_FIREBASE_EMULATORS=true`. For an Android Studio emulator, the documented host is `10.0.2.2`; for a USB device, use `127.0.0.1` with `adb reverse` for the required ports. Emulator phone authentication uses test phone numbers/codes configured in the emulator; it does not send real SMS. The Functions emulator disables App Check enforcement when `FUNCTIONS_EMULATOR` is `"true"`.

The README calls out Firebase CLI, Java/JDK, Android device/emulator setup, and port forwarding for physical devices. The emulator-backed flow can exercise phone sign-in and account provisioning, but still stops at `_AccountReadyScreen`. **Payment end-to-end behavior is NOT IMPLEMENTED.** No emulator integration test was run.

## 3. BACKEND — `functions/src/index.ts`

All seven callable exports use the shared `enforceAppCheck` setting. It is false only when `FUNCTIONS_EMULATOR === "true"`. All require authentication. User IDs are derived from `request.auth.uid`, not caller-supplied payload fields. `ensureAccountProfile` also takes the phone number from the verified auth token.

| Callable | Caller, validation, reads/writes, and errors |
|---|---|
| `getPaymentSetupStatus` | Any authenticated caller with App Check; no input. Reads/writes nothing. Returns payments disabled and providers `not_configured`. Explicit error: `unauthenticated`. The client does not call it. |
| `ensureAccountProfile` | Authenticated caller with App Check; requires auth `uid` and string `token.phone_number`. Reads `users/{uid}` and a candidate `accountNumbers/{number}`; creates both for a new account, or updates the profile phone and timestamp. Makes up to 10 reservation attempts. Explicit errors: `unauthenticated`, `data-loss`, `resource-exhausted`; other Firestore errors are not explicitly mapped. |
| `storeTransactionPin` | Authenticated caller with App Check; PIN must match four digits. Generates a random salt and writes `users/{uid}.transactionPin`. Explicit errors: `unauthenticated`, `invalid-argument`; Firestore failures are not explicitly mapped. |
| `verifyTransactionPin` | Authenticated caller with App Check; four-digit PIN required. Reads `users/{uid}.transactionPin`; returns `{valid: false}` if absent, otherwise a boolean. Explicit errors: `unauthenticated`, `invalid-argument`; Firestore failures are not explicitly mapped. |
| `deleteAccount` | Authenticated caller with App Check and `auth_time` within five minutes. Reads/deletes `users/{uid}`, retires the associated account-number record, writes an audit event, then deletes the Firebase Auth user. Explicit errors: `unauthenticated`, `failed-precondition`, `internal`; a missing Auth user returns `{deleted: true, alreadyDeleted: true}`. |
| `getProfile` | Authenticated caller with App Check; no input. Reads `users/{uid}` and takes phone number from the auth token. Explicit error: `unauthenticated`. |
| `updateProfile` | Authenticated caller with App Check. Allows only `fullName`, `email`, `dateOfBirth`, `gender`, and `address`; validates types, lengths, formats, and future dates. Writes those fields plus `updatedAt` to `users/{uid}`, then reads and returns the profile. Explicit errors: `unauthenticated`, `invalid-argument`; Firestore failures are not explicitly mapped. |

### Account deletion and retention

`deleteAccount` updates the account-number record in a Firestore transaction:

```ts
transaction.update(accountNumberRef, {
  status: "retired",
  retiredAt: FieldValue.serverTimestamp(),
  uid: FieldValue.delete(),
});
```

The account-number document is retained without a UID, and the reservation logic does not reissue retired numbers. There is **no expiry/retention duration** for these records. The audit document contains `event`, `result`, and `timestamp`, but no UID. Audit-write failures are swallowed. If Firebase Auth deletion fails after the Firestore transaction, the profile deletion and number retirement have already occurred; the callable returns `internal` without rolling those changes back.

There are **no Functions tests or emulator tests** in `functions/`. The package scripts are `build` and `lint`.

## 4. DATA AND STORAGE

### Firestore document shapes

The shapes present in code are:

- `users/{uid}`: `phoneNumber`, `accountNumber`, `createdAt`, `updatedAt`; optional profile fields `fullName`, `email`, `dateOfBirth`, `gender`, `address`; optional `transactionPin: {version, salt, hash, updatedAt}`.
- `accountNumbers/{accountNumber}`: initially `uid`, `createdAt`; after account deletion, retained with `status: "retired"`, `retiredAt`, and no `uid`.
- `auditEvents/{autoId}`: `event: "account_deleted"`, `result: "success"`, and `timestamp`.

Current `firestore.rules`, verbatim:

```text
rules_version = '2';

service cloud.firestore {
  match /databases/{database}/documents {
    match /{document=**} {
      allow read, write: if false;
    }
  }
}
```

Client Firestore reads and writes are denied; callable Functions access Firestore through the Admin SDK.

### Local storage

- **PIN:** `SecurePinRepository` in `lib/data/security_repository.dart` writes a `v1:salt:hash` record to Flutter Secure Storage key `hsk_data.transaction_pin.v1`. It generates 16 random bytes and hashes `'$salt:$pin'` with SHA-256. The server separately stores a salted SHA-256 hash in Firestore.
- **SharedPreferences:** `lib/data/settings_store.dart` uses `security.biometric_enabled`, `security.lock_timeout_minutes`, `preferences.theme_mode`, `preferences.language`, `preferences.hide_balance_by_default`, `preferences.reduce_visual_effects`, and `notifications.*` keys for transactions, promotions, security alerts, and product updates. Preview mode instead uses a static in-memory map.
- **Profile photo:** `LocalProfilePhotoRepository` in `lib/data/profile_photo_repository.dart` stores `profile/avatar.jpg` in the application documents directory. It is not uploaded to Firebase.

### Firebase-backed vs sample data

`_HskDataShellState._transactions` in `lib/screens/shell.dart` is static. The balance display animates to the literal `24500` in `lib/widgets/app_widgets.dart`; wallet summary values and transaction rows are also sample values. `lib/screens/service_forms.dart` contains static data plans and prices. `Ada Okafor` appears as a fallback and in `InMemoryProfileRepository` in `lib/data/profile_repository.dart`.

Home, Activity, Wallet, service/data-plan flows, and preview Profile use sample or local in-memory data. Personal-details code has Firebase callable implementations, but its screen is not reachable through normal startup routing.

## 5. FEATURES STATUS TABLE

Status describes the implementation in source. Where normal routing blocks access, that is noted.

| Feature | Status | Needs backend? | Notes |
|---|---|---:|---|
| Airtime | Preview only | Yes | Form/review only; no purchase callable/provider. |
| Data | Preview only | Yes | Bundles and prices are static; review only. |
| Electricity | Preview only | Yes | No provider/bill validation or purchase. |
| TV | Preview only | Yes | No provider/purchase integration. |
| Transfer | Preview only | Yes | No bank transfer. Also incorrectly shows the network selector. |
| Airtime-to-cash | Preview only | Yes | Form/review only. |
| Wallet funding | Preview only | Yes | No payment collection or virtual-account integration. |
| Wallet balance | Preview only | Yes | Hardcoded display value; no ledger/balance query. |
| Transaction history | Preview only | Yes | Static transaction list. |
| Profile photo | Working | No | Local camera/gallery, crop, copy, and remove. |
| Personal details save | Working | Yes | `getProfile`/`updateProfile` callables exist; screen is unreachable in normal flow. |
| PIN | Implemented | Yes | Signed-in users store and verify a scrypt-hashed PIN server-side with attempt lockout; local hashing is limited to no-Firebase preview mode. |
| Biometrics | Implemented | No | Device biometrics protect the optional app lock; the transaction PIN is the fallback. |
| Notifications settings | Preview only | Yes for delivery | Preferences persist locally; push registration/delivery is NOT IMPLEMENTED. |
| Help/support | Preview only | No | FAQ is local; contact values are placeholders; report prepares an email draft. |
| Theme | Working | No | System/light/dark modes are saved locally. |
| Language | Not implemented | No | English is the only enabled option; other choices are disabled. |
| Delete account | Working | Yes | Callable is implemented and requires recent auth; UI is inaccessible in normal flow due to routing. |
| Shine/glow effects | Working | No | Flutter-only effects and reduced-motion/global preference handling are present. |

## 6. SECURITY CHECK

- **Firestore and Storage rules:** Firestore denies all client reads and writes. Storage allows customers to access only their own profile image and restricts uploads to images no larger than 5 MiB. Emulator rule tests cover these policies.
- **Callable protection:** Functions enforce App Check outside emulator mode and derive customer identity from verified Firebase Auth. Password sign-in limits attempts to five per account/IP pair and 120 per source IP per 15-minute window; rate-limit records contain hashed identifiers, expire through the Firestore TTL policy, and throttling is audited.
- **Credentials and PINs:** Customer passwords use salted scrypt hashes and are compared in constant time. Server PINs use salted scrypt, transaction-based attempt lockout, and legacy SHA-256 records are upgraded after successful verification. Local PIN hashing is restricted to no-Firebase preview mode.
- **Client-controlled money values:** Wallet flows are backed by server-side validation and ledger logic in Cloud Functions; production payment-provider integration and verification still require separate deployment/configuration.
- **Secrets and dependency checks:** CI runs Gitleaks and `npm audit` for Functions dependencies. CI also runs Firestore and Storage rules tests against the Firebase emulators.

## 7. CODE QUALITY

### Project structure

`lib/` is organized into `screens/`, `data/`, `motion/`, `theme/`, and `widgets/`, with `lib/main.dart` composing screens as Dart `part` files. Backend code is in `functions/src/index.ts`. The only app test file found is `test/widget_test.dart`.

Largest first-party files by line count from the review:

| File | Lines |
|---|---:|
| `lib/screens/auth.dart` | 728 |
| `lib/screens/service_forms.dart` | 667 |
| `lib/widgets/app_widgets.dart` | 678 |
| `lib/screens/profile/help_support.dart` | 536 |
| `lib/screens/profile/preferences.dart` | 512 |
| `lib/screens/shell.dart` | 429 |
| `functions/src/index.ts` | 394 |

### Checks run

```text
flutter analyze: No issues found.
flutter test: All tests passed (11 tests).
npm --prefix functions run build: passed (tsc).
npm --prefix functions run lint: failed — 'eslint' is not recognized as an internal or external command.
```

The security workflow runs Functions tests, dependency auditing, secret scanning, and Firebase rules emulator tests on pushes and pull requests.

### Known bugs, TODOs, and placeholders

- Transfer service defaults to `requiresNetwork: true`; `_ServiceSheet._networkSelector` in `lib/screens/service_forms.dart` is shown for it, and network appears in the review despite Transfer not needing one. Airtime-to-cash also inherits the default.
- The phone-number example contains spaces, but the phone validation regex rejects spaces.
- `lib/screens/profile/help_support.dart` contains `support@example.com` and `https://wa.me/2348000000000`; legal screens and report text are placeholders.
- `ARCHITECTURE.md` is stale: it says server PIN verification and account deletion are not implemented, though current Functions code includes both. The Security screen also says PIN is not server-verified, despite repository calls to server PIN functions.

## 8. PERFORMANCE AND MOTION

When the Home shell is idle with effects enabled, **two effect-owned repeating controllers/tickers run**:

1. The single shared `ShineEffectScope` controller in `lib/motion/shine_effect.dart`.
2. The selected bottom-navigation icon's `GlowEffect` pulse controller in `lib/motion/glow_effect.dart`.

Other per-widget press-shine and glow controllers are allocated but do not continuously run while idle. Home's current wallet actions are labelled “Add money”/“Send money” and use press shine, so **Home has no idle-shining buttons**. “Fund”/“Withdraw” are configured for idle shine on the Wallet view. The shared shell shine scope still ticks.

The scope uses `slots: 2`, a 600 ms stagger, and a default 900 ms sweep in a 4.6-second cycle. It can limit overlap to two sweeps if each slot is assigned to one widget, but **does not enforce unique slot assignments**. It pauses for app lifecycle changes, disabled `TickerMode`, system reduced motion, and the global preference. `GlowIcon` exists but is not used by the screens.

System reduced motion suppresses shine and leaves a static low-intensity glow. “Reduce visual effects” suppresses both shine and glow. Light-mode glow opacity is lower than dark-mode opacity. Profile-mode jank/performance-overlay measurement was not run.

## 9. NEXT STEPS

| Priority | Recommendation | Reason | Effort |
|---:|---|---|---|
| 1 | Route successful provisioning into an authenticated app shell. | Normal users currently stop at Account Ready and cannot reach the app. | Medium |
| 2 | Make project ID a real configuration value and validate it. | Current code hardcodes `demo-hsk-data`; the example's project-ID key is ignored. | Small |
| 3 | Remove the network selector from Transfer and test each service form. | Transfer currently inherits the network-required default. | Small |
| 4 | Implement server-owned payment flows, pricing, ledger, idempotency, and provider verification. | All payment surfaces are previews; client amounts/prices cannot be trusted. | Large |
| 5 | Keep production App Check, Firestore TTL, and deployed rules enabled and verified for each Firebase project/platform. | Repository configuration alone does not apply Firebase Console settings or deploy security policies. | Small |
| 6 | Add Functions callable and emulator integration tests. | Current tests do not exercise every callable, App Check production enforcement, deletion, or provider integration. | Medium |
| 7 | Implement app-lock lifecycle behavior using biometric and timeout settings. | The preferences are saved but do not lock/unlock the app. | Medium |
| 8 | Make deletion retries and audit failures observable and safely recoverable. | Firestore deletion commits before Auth deletion; audit failures are silently ignored. | Medium |
| 9 | Implement push registration and delivery for notification preferences. | Current toggles only persist local booleans. | Large |
| 10 | Replace support/legal placeholders, enable real language options, and update stale architecture/security copy. | Contact details are placeholders, non-English options are disabled, and documentation disagrees with code. | Small |

---

**Validation note:** Flutter analysis and the 11 Flutter tests passed. The Functions TypeScript build passed. Functions lint did not run successfully because ESLint is unavailable in the current Functions setup. No emulator or profile-mode performance test was run.
