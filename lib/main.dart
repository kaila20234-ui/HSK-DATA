import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'firebase_options.dart';

part 'motion/shine_effect.dart';
part 'motion/glow_effect.dart';
part 'motion/glow_icon.dart';
part 'motion/pressable_effects.dart';
part 'theme/app_colors.dart';
part 'theme/app_spacing.dart';
part 'theme/app_text_styles.dart';
part 'theme/app_theme.dart';
part 'widgets/app_widgets.dart';
part 'screens/auth.dart';
part 'screens/account_ready.dart';
part 'screens/shell.dart';
part 'screens/home.dart';
part 'screens/activity.dart';
part 'screens/wallet.dart';
part 'screens/profile.dart';
part 'screens/profile/profile_header.dart';
part 'data/profile_photo_repository.dart';
part 'screens/profile/personal_details.dart';
part 'screens/profile/security.dart';
part 'screens/profile/pin_setup.dart';
part 'screens/profile/notifications.dart';
part 'screens/profile/help_support.dart';
part 'screens/profile/preferences.dart';
part 'data/profile_repository.dart';
part 'data/settings_store.dart';
part 'data/security_repository.dart';
part 'screens/service_forms.dart';

const skipAuthForDev = bool.fromEnvironment(
  'SKIP_AUTH_FOR_DEV',
  defaultValue: false,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DefaultFirebaseOptions.validateProjectId();
  var firebaseReady = false;
  if (useFirebaseEmulators && !kDebugMode) {
    throw StateError('Firebase emulators can only be used in debug builds.');
  }
  if (skipAuthForDev && !kDebugMode) {
    throw StateError('Authentication can only be skipped in debug builds.');
  }
  if (!skipAuthForDev &&
      (DefaultFirebaseOptions.isConfigured || useFirebaseEmulators)) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (kDebugMode && useFirebaseEmulators) {
      await FirebaseAuth.instance.useAuthEmulator(firebaseEmulatorHost, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(
        firebaseEmulatorHost,
        8080,
      );
      FirebaseFunctions.instance.useFunctionsEmulator(
        firebaseEmulatorHost,
        5001,
      );
    } else {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );
    }
    firebaseReady = true;
  }
  runApp(
    HskDataApp(firebaseReady: firebaseReady, skipAuthForDev: skipAuthForDev),
  );
}
