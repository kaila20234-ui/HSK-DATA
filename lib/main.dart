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
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/generated/app_localizations.dart';
import 'firebase_options.dart';
import 'data/vtpass_sandbox_phones.dart';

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
part 'screens/app_lock.dart';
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
part 'data/wallet_repository.dart';
part 'data/purchase_repository.dart';
part 'data/wallet_funding_repository.dart';
part 'data/settings_store.dart';
part 'data/security_repository.dart';
part 'data/push_notification_repository.dart';
part 'data/support_config.dart';
part 'data/support_repository.dart';
part 'screens/service_forms.dart';
part 'screens/purchase_flow.dart';
part 'screens/add_money.dart';

const skipAuthForDev = bool.fromEnvironment(
  'SKIP_AUTH_FOR_DEV',
  defaultValue: false,
);
const functionsRegion = String.fromEnvironment(
  'FUNCTIONS_REGION',
  defaultValue: 'us-central1',
);

FirebaseFunctions get regionalFunctions =>
    FirebaseFunctions.instanceFor(region: functionsRegion);

AppLocalizations _appL10n(BuildContext context) =>
    AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('en'));

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DefaultFirebaseOptions.validateProjectId();
  var firebaseReady = false;
  validateBuildFlags(
    isDebugBuild: kDebugMode,
    useEmulators: useFirebaseEmulators,
    skipAuthForDev: skipAuthForDev,
  );
  if (!skipAuthForDev &&
      (DefaultFirebaseOptions.isConfigured || useFirebaseEmulators)) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      if (kDebugMode && useFirebaseEmulators) {
        await FirebaseAuth.instance.useAuthEmulator(firebaseEmulatorHost, 9099);
        FirebaseFirestore.instance.useFirestoreEmulator(
          firebaseEmulatorHost,
          8080,
        );
        regionalFunctions.useFunctionsEmulator(firebaseEmulatorHost, 5001);
        FirebaseStorage.instance.useStorageEmulator(firebaseEmulatorHost, 9199);
      } else {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: androidAppCheckProvider(isDebugBuild: kDebugMode),
        );
      }
      firebaseReady = true;
    } catch (error, stackTrace) {
      if (!kReleaseMode) rethrow;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'startup',
          context: ErrorDescription('while initializing Firebase'),
        ),
      );
    }
  }
  if (kReleaseMode && !firebaseReady) {
    runApp(const _FirebaseStartupErrorApp());
    return;
  }
  runApp(
    HskDataApp(firebaseReady: firebaseReady, skipAuthForDev: skipAuthForDev),
  );
}

class _FirebaseStartupErrorApp extends StatelessWidget {
  const _FirebaseStartupErrorApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HSK-DATA',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded, size: 48),
                  const SizedBox(height: 16),
                  Text(
                    'Unable to start HSK-DATA',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Secure services are unavailable right now. Please try again later.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
