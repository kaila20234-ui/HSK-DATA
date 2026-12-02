import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'admin/admin_portal.dart';
import 'firebase_options.dart';

const _functionsRegion = String.fromEnvironment(
  'FUNCTIONS_REGION',
  defaultValue: 'us-central1',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    throw UnsupportedError('The HSK-DATA admin portal is web-only.');
  }
  if (!kDebugMode && useFirebaseEmulators) {
    throw StateError('Firebase emulators can only be used in debug builds.');
  }

  await Firebase.initializeApp(options: DefaultFirebaseOptions.adminWeb);
  if (kDebugMode && useFirebaseEmulators) {
    await FirebaseAuth.instance.useAuthEmulator(firebaseEmulatorHost, 9099);
    FirebaseFunctions.instanceFor(
      region: _functionsRegion,
    ).useFunctionsEmulator(firebaseEmulatorHost, 5001);
  } else {
    if (adminFirebaseAppCheckSiteKey.isEmpty) {
      throw StateError(
        'Set FIREBASE_APP_CHECK_SITE_KEY before launching the admin portal.',
      );
    }
    await FirebaseAppCheck.instance.activate(
      providerWeb: ReCaptchaV3Provider(adminFirebaseAppCheckSiteKey),
    );
  }

  runApp(const AdminPortalApp());
}
