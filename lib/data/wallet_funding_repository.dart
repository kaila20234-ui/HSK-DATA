part of '../main.dart';

const walletFundingMinAmountKobo = 10_000;
const walletFundingMaxAmountKobo = 10_000_000;

class WalletFundingAttempt {
  WalletFundingAttempt({required this.amountKobo, String? idempotencyKey})
    : idempotencyKey = idempotencyKey ?? _newIdempotencyKey();

  final int amountKobo;
  final String idempotencyKey;

  static String _newIdempotencyKey() {
    final random = math.Random.secure();
    final bytes = List<int>.generate(24, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}

class WalletFundingInitialization {
  const WalletFundingInitialization({
    required this.reference,
    required this.authorizationUrl,
    required this.accessCode,
  });

  final String reference;
  final Uri authorizationUrl;
  final String accessCode;

  factory WalletFundingInitialization.fromCallableData(Object? value) {
    if (value is! Map ||
        value['reference'] is! String ||
        value['authorizationUrl'] is! String ||
        value['accessCode'] is! String) {
      throw StateError('The funding service returned an invalid response.');
    }
    final reference = value['reference'] as String;
    final rawUrl = value['authorizationUrl'] as String;
    final accessCode = value['accessCode'] as String;
    final authorizationUrl = Uri.tryParse(rawUrl);
    if (reference.isEmpty ||
        accessCode.isEmpty ||
        authorizationUrl == null ||
        authorizationUrl.scheme != 'https' ||
        authorizationUrl.host != 'checkout.paystack.com') {
      throw StateError('The funding service returned an invalid response.');
    }
    return WalletFundingInitialization(
      reference: reference,
      authorizationUrl: authorizationUrl,
      accessCode: accessCode,
    );
  }
}

abstract interface class WalletFundingRepository {
  Future<WalletFundingInitialization> initializeWalletFunding({
    required WalletFundingAttempt attempt,
  });

  Future<bool> verifyWalletFunding({required String reference});
}

class FirebaseWalletFundingRepository implements WalletFundingRepository {
  FirebaseWalletFundingRepository({FirebaseFunctions? functions})
    : _functions = functions;

  final FirebaseFunctions? _functions;

  FirebaseFunctions get _callables => _functions ?? FirebaseFunctions.instance;

  @override
  Future<WalletFundingInitialization> initializeWalletFunding({
    required WalletFundingAttempt attempt,
  }) async {
    final result = await _callables
        .httpsCallable('initializeWalletFunding')
        .call({
          'amountKobo': attempt.amountKobo,
          'idempotencyKey': attempt.idempotencyKey,
        });
    return WalletFundingInitialization.fromCallableData(result.data);
  }

  @override
  Future<bool> verifyWalletFunding({required String reference}) async {
    final result = await _callables.httpsCallable('verifyWalletFunding').call({
      'reference': reference,
    });
    if (result.data is! Map || (result.data as Map)['credited'] is! bool) {
      throw StateError('The funding service returned an invalid status.');
    }
    return (result.data as Map)['credited'] as bool;
  }
}
