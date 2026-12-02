part of '../main.dart';

class PushNotificationRepository {
  PushNotificationRepository({
    FirebaseMessaging? messaging,
    FirebaseFunctions? functions,
  }) : _messaging = messaging ?? FirebaseMessaging.instance,
       _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseMessaging _messaging;
  final FirebaseFunctions _functions;

  Future<bool> requestPermissionAndRegister() async {
    if (useFirebaseEmulators) return false;

    final settings = await _messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      return false;
    }

    await _messaging.setAutoInitEnabled(true);
    // Functions Admin SDK multicast requires an FCM registration token.
    // ignore: deprecated_member_use
    final token = await _messaging.getToken();
    if (token == null || token.isEmpty) return false;
    await _functions.httpsCallable('registerFcmToken').call({
      'token': token,
      'platform': defaultTargetPlatform.name,
    });
    return true;
  }

  Future<void> unregisterCurrentToken() async {
    if (useFirebaseEmulators) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    // Functions Admin SDK multicast requires an FCM registration token.
    // ignore: deprecated_member_use
    final token = await _messaging.getToken();
    if (token == null || token.isEmpty) return;
    await _functions.httpsCallable('unregisterFcmToken').call({
      'token': token,
    });
  }

  Future<void> writePreference(String key, bool enabled) async {
    await _functions.httpsCallable('updateNotificationPreferences').call({
      'preferences': {key: enabled},
    });
  }
}

Future<void> signOutWithNotificationCleanup() async {
  try {
    await PushNotificationRepository().unregisterCurrentToken();
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'notifications',
        context: ErrorDescription('while removing the signed-in device token'),
      ),
    );
  }
  await FirebaseAuth.instance.signOut();
}
