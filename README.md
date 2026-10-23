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

## Local Firebase emulator development

The Firebase emulators let the app test phone sign-in and server-side account
creation locally. They do not send real SMS or move real money.

The emulator ports are configured in `firebase.json`, including Authentication
on `9099`. In PowerShell, start the emulators from the project root:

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

## Requirements before live launch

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
   app's API key, app ID, sender ID, and project ID. These are Firebase app
   configuration values, not provider payment secrets.
6. In the Firebase console, enable App Check for the Android app. Run the
   debug app once and register its printed App Check debug token in the Firebase
   console. Production builds use Play Integrity.
7. Create a Cloud Firestore database. Client Firestore access is denied by
   default; account records are created only by trusted server code.
8. Install the Firebase CLI, sign in, select your Firebase project with
   `firebase use --add`, then deploy from the project root:

   ```powershell
   firebase deploy --only firestore:rules,functions
   ```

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
