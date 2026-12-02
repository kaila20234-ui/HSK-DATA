import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

const useFirebaseEmulators = bool.fromEnvironment(
  'USE_FIREBASE_EMULATORS',
  defaultValue: false,
);
const firebaseEmulatorHost = String.fromEnvironment(
  'FIREBASE_EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);
const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
const firebaseStorageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
const adminFirebaseWebAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
const adminFirebaseAuthDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
const adminFirebaseAppCheckSiteKey = String.fromEnvironment(
  'FIREBASE_APP_CHECK_SITE_KEY',
);
const _emulatorProjectId = 'demo-hsk-data';
const _emulatorStorageBucket = 'demo-hsk-data.firebasestorage.app';
const _emulatorAndroidAppId = '1:1234567890:android:0123456789abcdef';
const _emulatorWebAppId = '1:1234567890:web:0123456789abcdef';
const _emulatorMessagingSenderId = '1234567890';

bool canUseDevSignIn({
  required bool isDebugBuild,
  required bool useEmulators,
}) => isDebugBuild && useEmulators;

void validateBuildFlags({
  required bool isDebugBuild,
  required bool useEmulators,
  required bool skipAuthForDev,
}) {
  if (!isDebugBuild && useEmulators) {
    throw StateError('Firebase emulators can only be used in debug builds.');
  }
  if (!isDebugBuild && skipAuthForDev) {
    throw StateError('Authentication can only be skipped in debug builds.');
  }
}

void validateFirebaseOptionsMode({
  required bool isDebugBuild,
  required bool useEmulators,
  required bool containsEmulatorOptions,
}) {
  if (containsEmulatorOptions && !(isDebugBuild && useEmulators)) {
    throw StateError('Emulator Firebase options require debug emulator mode.');
  }
}

AndroidAppCheckProvider androidAppCheckProvider({required bool isDebugBuild}) =>
    isDebugBuild
    ? const AndroidDebugProvider()
    : const AndroidPlayIntegrityProvider();

class DefaultFirebaseOptions {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const messagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );
  static String get projectId => firebaseProjectId.isNotEmpty
      ? firebaseProjectId
      : useFirebaseEmulators
      ? _emulatorProjectId
      : '';
  static String get storageBucket => firebaseStorageBucket.isNotEmpty
      ? firebaseStorageBucket
      : useFirebaseEmulators
      ? _emulatorStorageBucket
      : '';
  static const emulatorApiKey = 'AIzaSyDemoEmulatorKey000000000000000000';

  static bool isValidProjectId(String value) =>
      value.length >= 6 &&
      value.length <= 30 &&
      RegExp(r'^[a-z][a-z0-9-]*[a-z0-9]$').hasMatch(value);

  static bool containsEmulatorOptions({
    required String apiKey,
    required String appId,
    required String messagingSenderId,
    required String projectId,
    required String storageBucket,
  }) =>
      apiKey == emulatorApiKey ||
      appId == _emulatorAndroidAppId ||
      appId == _emulatorWebAppId ||
      messagingSenderId == _emulatorMessagingSenderId ||
      projectId.startsWith('demo-') ||
      storageBucket == _emulatorStorageBucket;

  static bool get _containsEmulatorOptions => containsEmulatorOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    storageBucket: storageBucket,
  );

  static void validateProjectId() {
    if (projectId.isEmpty) return;
    if (!isValidProjectId(projectId)) {
      throw StateError(
        'FIREBASE_PROJECT_ID must be 6–30 lowercase letters, digits, or '
        'hyphens, starting with a letter and ending with a letter or digit.',
      );
    }
  }

  static bool _hasConfiguredValue(String value) =>
      value.isNotEmpty && !value.startsWith('YOUR_');

  static bool get isConfigured =>
      _hasConfiguredValue(apiKey) &&
      _hasConfiguredValue(appId) &&
      _hasConfiguredValue(messagingSenderId) &&
      _hasConfiguredValue(storageBucket) &&
      isValidProjectId(projectId);

  static bool get isAdminWebConfigured =>
      isConfigured &&
      _hasConfiguredValue(adminFirebaseWebAppId) &&
      (adminFirebaseAuthDomain.isEmpty ||
          _hasConfiguredValue(adminFirebaseAuthDomain));

  static FirebaseOptions get adminWeb {
    validateProjectId();
    if (useFirebaseEmulators && kDebugMode) {
      return FirebaseOptions(
        apiKey: emulatorApiKey,
        appId: '1:1234567890:web:0123456789abcdef',
        messagingSenderId: '1234567890',
        projectId: projectId,
        authDomain: 'localhost',
        storageBucket: storageBucket,
      );
    }
    validateFirebaseOptionsMode(
      isDebugBuild: kDebugMode,
      useEmulators: useFirebaseEmulators,
      containsEmulatorOptions: _containsEmulatorOptions,
    );
    if (!isAdminWebConfigured) {
      throw StateError(
        'Configure Firebase web app values before launching the admin portal.',
      );
    }
    return FirebaseOptions(
      apiKey: apiKey,
      appId: adminFirebaseWebAppId,
      messagingSenderId: messagingSenderId,
      projectId: projectId,
      authDomain: adminFirebaseAuthDomain.isEmpty
          ? '$projectId.firebaseapp.com'
          : adminFirebaseAuthDomain,
      storageBucket: storageBucket,
    );
  }

  static FirebaseOptions get currentPlatform {
    validateProjectId();
    if (useFirebaseEmulators && !kDebugMode) {
      throw StateError('Firebase emulators can only be used in debug builds.');
    }
    validateFirebaseOptionsMode(
      isDebugBuild: kDebugMode,
      useEmulators: useFirebaseEmulators,
      containsEmulatorOptions: _containsEmulatorOptions,
    );
    if (kDebugMode && useFirebaseEmulators && !isConfigured) {
      return FirebaseOptions(
        apiKey: emulatorApiKey,
        appId: _emulatorAndroidAppId,
        messagingSenderId: _emulatorMessagingSenderId,
        projectId: projectId,
        storageBucket: storageBucket,
      );
    }
    if (!isConfigured) {
      throw StateError('Firebase options are not configured.');
    }

    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: messagingSenderId,
      projectId: projectId,
      storageBucket: storageBucket,
    );
  }
}
