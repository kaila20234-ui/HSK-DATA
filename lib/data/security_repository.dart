part of '../main.dart';

abstract interface class PinRepository {
  Future<bool> hasPin();
  Future<bool> verifyPin(String pin);
  Future<void> savePin(String pin);
  Future<void> changePin({required String currentPin, required String newPin});
  Future<void> clear();
}

class SecurePinRepository implements PinRepository {
  // Local PIN hashing is only used when Firebase is not initialized (preview).
  const SecurePinRepository({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const _storageKey = 'hsk_data.transaction_pin.v1';
  final FlutterSecureStorage _storage;

  void _ensureLocalPinFallbackAllowed() {
    if (kReleaseMode) {
      throw StateError("Can't verify right now, try again");
    }
  }

  @override
  Future<bool> hasPin() async {
    if (Firebase.apps.isNotEmpty) {
      if (FirebaseAuth.instance.currentUser == null) {
        throw StateError("Can't verify right now, try again");
      }
      try {
        final result = await FirebaseFunctions.instance
            .httpsCallable('hasTransactionPinStored')
            .call();
        return result.data is Map && (result.data as Map)['hasPin'] == true;
      } on FirebaseFunctionsException {
        throw StateError("Can't verify right now, try again");
      } on FirebaseAuthException {
        throw StateError("Can't verify right now, try again");
      } on PlatformException {
        throw StateError("Can't verify right now, try again");
      } on MissingPluginException {
        throw StateError("Can't verify right now, try again");
      } catch (_) {
        throw StateError("Can't verify right now, try again");
      }
    }
    _ensureLocalPinFallbackAllowed();
    return await _storage.read(key: _storageKey) != null;
  }

  @override
  Future<bool> verifyPin(String pin) async {
    _validatePin(pin);
    if (Firebase.apps.isNotEmpty) {
      if (FirebaseAuth.instance.currentUser == null) {
        throw StateError("Can't verify right now, try again");
      }
      try {
        final result = await FirebaseFunctions.instance
            .httpsCallable('verifyTransactionPin')
            .call({'pin': pin});
        if (result.data is Map && (result.data as Map)['valid'] is bool) {
          return (result.data as Map)['valid'] as bool;
        }
        throw StateError("Can't verify right now, try again");
      } on FirebaseFunctionsException catch (error) {
        if (error.code == 'resource-exhausted') {
          throw StateError(error.message ?? 'PIN locked. Try again later.');
        }
        throw StateError("Can't verify right now, try again");
      } on FirebaseAuthException {
        throw StateError("Can't verify right now, try again");
      } on PlatformException {
        throw StateError("Can't verify right now, try again");
      } on MissingPluginException {
        throw StateError("Can't verify right now, try again");
      } catch (_) {
        throw StateError("Can't verify right now, try again");
      }
    }
    _ensureLocalPinFallbackAllowed();
    return _verifyLocalPin(pin);
  }

  @override
  Future<void> savePin(String pin) async {
    _validatePin(pin);
    if (Firebase.apps.isNotEmpty) {
      if (FirebaseAuth.instance.currentUser == null) {
        throw StateError("Can't save PIN right now, try again");
      }
      try {
        await FirebaseFunctions.instance
            .httpsCallable('storeTransactionPin')
            .call({'pin': pin});
        await _storage.write(key: _storageKey, value: 'server:v1');
        return;
      } on FirebaseFunctionsException {
        throw StateError("Can't save PIN right now, try again");
      } on FirebaseAuthException {
        throw StateError("Can't save PIN right now, try again");
      } on PlatformException {
        throw StateError("Can't save PIN right now, try again");
      } on MissingPluginException {
        throw StateError("Can't save PIN right now, try again");
      } catch (_) {
        throw StateError("Can't save PIN right now, try again");
      }
    }

    _ensureLocalPinFallbackAllowed();
    final random = math.Random.secure();
    final salt = base64UrlEncode(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    await _storage.write(
      key: _storageKey,
      value: 'v1:$salt:${_hash(pin, salt)}',
    );
  }

  @override
  Future<void> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    _validatePin(currentPin);
    _validatePin(newPin);
    if (Firebase.apps.isNotEmpty) {
      if (FirebaseAuth.instance.currentUser == null) {
        throw StateError("Can't change PIN right now, try again");
      }
      try {
        await FirebaseFunctions.instance
            .httpsCallable('changeTransactionPin')
            .call({'currentPin': currentPin, 'newPin': newPin});
        await _storage.write(key: _storageKey, value: 'server:v1');
        return;
      } on FirebaseFunctionsException catch (error) {
        if (error.code == 'resource-exhausted' ||
            error.code == 'permission-denied') {
          throw StateError(error.message ?? 'Current PIN is incorrect.');
        }
        throw StateError("Can't change PIN right now, try again");
      } on FirebaseAuthException {
        throw StateError("Can't change PIN right now, try again");
      } on PlatformException {
        throw StateError("Can't change PIN right now, try again");
      } on MissingPluginException {
        throw StateError("Can't change PIN right now, try again");
      } catch (_) {
        throw StateError("Can't change PIN right now, try again");
      }
    }

    _ensureLocalPinFallbackAllowed();
    if (!await _verifyLocalPin(currentPin)) {
      throw StateError('Current PIN is incorrect.');
    }
    await savePin(newPin);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _storageKey);
  }

  Future<bool> _verifyLocalPin(String pin) async {
    final record = await _storage.read(key: _storageKey);
    if (record == null) return false;
    if (record == 'server:v1') {
      throw StateError("Can't verify right now, try again");
    }
    final parts = record.split(':');
    if (parts.length != 3 || parts[0] != 'v1' || parts[1].isEmpty) {
      throw StateError('Stored PIN data is invalid. Please reset the PIN.');
    }
    return _hash(pin, parts[1]) == parts[2];
  }

  static String _hash(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static void _validatePin(String pin) {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw ArgumentError.value(pin, 'pin', 'PIN must contain four digits.');
    }
  }
}
