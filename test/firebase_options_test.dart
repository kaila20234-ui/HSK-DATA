import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hsk_data/firebase_options.dart';

void main() {
  test('emulator API key has Firebase-compatible format', () {
    expect(DefaultFirebaseOptions.emulatorApiKey, hasLength(39));
    expect(DefaultFirebaseOptions.emulatorApiKey, startsWith('AIza'));
  });

  test('Firebase project ID uses its compile-time value', () {
    expect(DefaultFirebaseOptions.projectId, firebaseProjectId);
    if (DefaultFirebaseOptions.projectId.isNotEmpty) {
      expect(
        DefaultFirebaseOptions.isValidProjectId(
          DefaultFirebaseOptions.projectId,
        ),
        isTrue,
      );
    }
  });

  test(
    'Firebase Storage bucket uses its compile-time value without a real-mode fallback',
    () {
      expect(DefaultFirebaseOptions.storageBucket, firebaseStorageBucket);
      if (!useFirebaseEmulators && firebaseStorageBucket.isEmpty) {
        expect(DefaultFirebaseOptions.storageBucket, isEmpty);
      }
    },
  );

  test('Firebase project ID validation rejects invalid values', () {
    expect(DefaultFirebaseOptions.isValidProjectId('Bad_Project'), isFalse);
    expect(DefaultFirebaseOptions.isValidProjectId('short'), isFalse);
    expect(
      DefaultFirebaseOptions.isValidProjectId(List.filled(31, 'a').join()),
      isFalse,
    );
  });

  test('release builds reject emulator and auth-bypass flags', () {
    expect(
      () => validateBuildFlags(
        isDebugBuild: false,
        useEmulators: true,
        skipAuthForDev: false,
      ),
      throwsStateError,
    );
    expect(
      () => validateBuildFlags(
        isDebugBuild: false,
        useEmulators: false,
        skipAuthForDev: true,
      ),
      throwsStateError,
    );
  });

  test('Dev sign-in is available only in debug emulator builds', () {
    expect(canUseDevSignIn(isDebugBuild: true, useEmulators: true), isTrue);
    expect(canUseDevSignIn(isDebugBuild: true, useEmulators: false), isFalse);
    expect(canUseDevSignIn(isDebugBuild: false, useEmulators: true), isFalse);
  });

  test('App Check uses debug provider in debug builds', () {
    expect(
      androidAppCheckProvider(isDebugBuild: true),
      isA<AndroidDebugProvider>(),
    );
  });

  test('App Check uses Play Integrity outside debug builds', () {
    expect(
      androidAppCheckProvider(isDebugBuild: false),
      isA<AndroidPlayIntegrityProvider>(),
    );
  });
}
