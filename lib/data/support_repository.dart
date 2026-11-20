part of '../main.dart';

abstract interface class SupportRepository {
  Future<void> submitReport({
    required String category,
    required String description,
    required String appVersion,
  });
}

class FirebaseSupportRepository implements SupportRepository {
  const FirebaseSupportRepository();

  @override
  Future<void> submitReport({
    required String category,
    required String description,
    required String appVersion,
  }) async {
    if (Firebase.apps.isEmpty || FirebaseAuth.instance.currentUser == null) {
      throw StateError('Sign in before sending a support report.');
    }
    await FirebaseFunctions.instance.httpsCallable('submitSupportReport').call({
      'category': category,
      'description': description,
      'appVersion': appVersion,
    });
  }
}
