import 'package:flutter_test/flutter_test.dart';
import 'package:hsk_data/firebase_options.dart';

void main() {
  test('emulator API key has Firebase-compatible format', () {
    expect(DefaultFirebaseOptions.emulatorApiKey, hasLength(39));
    expect(DefaultFirebaseOptions.emulatorApiKey, startsWith('AIza'));
  });

  test('Firebase project ID uses its compile-time value', () {
    expect(DefaultFirebaseOptions.projectId, firebaseProjectId);
    expect(
      DefaultFirebaseOptions.isValidProjectId(DefaultFirebaseOptions.projectId),
      isTrue,
    );
  });

  test('Firebase project ID validation rejects invalid values', () {
    expect(DefaultFirebaseOptions.isValidProjectId('Bad_Project'), isFalse);
    expect(DefaultFirebaseOptions.isValidProjectId('short'), isFalse);
    expect(
      DefaultFirebaseOptions.isValidProjectId(List.filled(31, 'a').join()),
      isFalse,
    );
  });
}
