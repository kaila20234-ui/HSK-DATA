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
const firebaseProjectId = String.fromEnvironment(
  'FIREBASE_PROJECT_ID',
  defaultValue: 'demo-hsk-data',
);

class DefaultFirebaseOptions {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const messagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );
  static const projectId = firebaseProjectId;
  static const emulatorApiKey = 'AIzaSyDemoEmulatorKey000000000000000000';

  static bool isValidProjectId(String value) =>
      value.length >= 6 &&
      value.length <= 30 &&
      RegExp(r'^[a-z][a-z0-9-]*[a-z0-9]$').hasMatch(value);

  static void validateProjectId() {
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
      isValidProjectId(projectId);

  static FirebaseOptions get currentPlatform {
    validateProjectId();
    if (useFirebaseEmulators && !kDebugMode) {
      throw StateError('Firebase emulators can only be used in debug builds.');
    }
    if (kDebugMode && useFirebaseEmulators && !isConfigured) {
      return const FirebaseOptions(
        apiKey: emulatorApiKey,
        appId: '1:1234567890:android:0123456789abcdef',
        messagingSenderId: '1234567890',
        projectId: projectId,
      );
    }
    if (!isConfigured) {
      throw StateError('Firebase options are not configured.');
    }

    return const FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: messagingSenderId,
      projectId: projectId,
    );
  }
}
