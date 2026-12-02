part of '../main.dart';

class PurchaseAttempt {
  PurchaseAttempt({
    required this.service,
    required Map<String, Object?> details,
    this.displayAmountKobo,
    String? idempotencyKey,
  }) : details = Map.unmodifiable(details),
       idempotencyKey = idempotencyKey ?? _newIdempotencyKey();

  final String service;
  final Map<String, Object?> details;
  final int? displayAmountKobo;
  final String idempotencyKey;

  static String _newIdempotencyKey() {
    final random = math.Random.secure();
    final bytes = List<int>.generate(24, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}

class PurchaseResult {
  const PurchaseResult({
    required this.transactionId,
    required this.status,
    required this.amountKobo,
    required this.reference,
    required this.createdAt,
    this.failureReason,
    this.providerToken,
    this.providerUnits,
  });

  final String transactionId;
  final String status;
  final int amountKobo;
  final String reference;
  final DateTime createdAt;
  final String? failureReason;
  final String? providerToken;
  final String? providerUnits;

  factory PurchaseResult.fromCallableData(Object? value) {
    if (value is Map && value['transaction'] is Map) {
      value = value['transaction'];
    }
    if (value is! Map) {
      throw StateError('The transaction service returned an invalid result.');
    }
    final id = value['transactionId'] ?? value['id'];
    final status = value['status'];
    final amount = value['amountKobo'];
    final reference = value['providerReference'] ?? id;
    final rawDate = value['createdAt'] ?? value['updatedAt'];
    final createdAt = _callableDate(rawDate);
    if (id is! String ||
        id.isEmpty ||
        status is! String ||
        !const {
          'pending',
          'processing',
          'success',
          'failed',
          'reversed',
          'needs_review',
        }.contains(status) ||
        amount is! int ||
        amount < 0 ||
        reference is! String ||
        reference.isEmpty ||
        createdAt == null) {
      throw StateError('The transaction service returned an invalid result.');
    }
    return PurchaseResult(
      transactionId: id,
      status: status,
      amountKobo: amount,
      reference: reference,
      createdAt: createdAt,
      failureReason: _optionalString(value['failureReason']),
      providerToken: _optionalString(value['providerToken']),
      providerUnits: _optionalString(value['providerUnits']),
    );
  }
}

class BillerVerificationResult {
  const BillerVerificationResult({required this.maskedName});

  final String maskedName;

  factory BillerVerificationResult.fromCallableData(Object? value) {
    if (value is! Map ||
        value['maskedName'] is! String ||
        (value['maskedName'] as String).trim().isEmpty) {
      throw StateError('Biller verification returned an invalid response.');
    }
    return BillerVerificationResult(maskedName: value['maskedName'] as String);
  }
}

class RecipientLookupResult {
  const RecipientLookupResult({required this.maskedName});

  final String maskedName;

  factory RecipientLookupResult.fromCallableData(Object? value) {
    if (value is! Map || value['maskedName'] is! String) {
      throw StateError('Recipient lookup returned an invalid response.');
    }
    final name = value['maskedName'] as String;
    if (name.trim().isEmpty) {
      throw StateError('Recipient lookup did not return a masked name.');
    }
    return RecipientLookupResult(maskedName: name);
  }
}

abstract interface class PurchaseRepository {
  Future<PurchaseResult> createPurchase({
    required PurchaseAttempt attempt,
    required String pin,
  });

  Future<RecipientLookupResult> lookupRecipient(String accountNumber);

  Future<BillerVerificationResult> verifyMeter({
    required String provider,
    required String meterNumber,
    required String meterType,
  });

  Future<BillerVerificationResult> verifySmartcard({
    required String provider,
    required String smartcardNumber,
  });

  Future<PurchaseResult> createTransfer({
    required PurchaseAttempt attempt,
    required String pin,
  });

  Future<int> devCreditWallet({required int amountKobo});
}

class FirebasePurchaseRepository implements PurchaseRepository {
  FirebasePurchaseRepository({FirebaseFunctions? functions})
    : _functions = functions;

  final FirebaseFunctions? _functions;
  FirebaseFunctions get _callables => _functions ?? FirebaseFunctions.instance;

  @override
  Future<PurchaseResult> createPurchase({
    required PurchaseAttempt attempt,
    required String pin,
  }) async {
    final result = await _callables.httpsCallable('createPurchase').call({
      'service': attempt.service,
      'details': attempt.details,
      if (attempt.service == 'airtime' && attempt.displayAmountKobo != null)
        'amountKobo': attempt.displayAmountKobo,
      'idempotencyKey': attempt.idempotencyKey,
      'pin': pin,
    });
    return PurchaseResult.fromCallableData(result.data);
  }

  @override
  Future<RecipientLookupResult> lookupRecipient(String accountNumber) async {
    final result = await _callables.httpsCallable('lookupRecipient').call({
      'accountNumber': accountNumber,
    });
    return RecipientLookupResult.fromCallableData(result.data);
  }

  @override
  Future<BillerVerificationResult> verifyMeter({
    required String provider,
    required String meterNumber,
    required String meterType,
  }) async {
    final result = await _callables.httpsCallable('verifyMeter').call({
      'provider': provider,
      'meterNumber': meterNumber,
      'meterType': meterType,
    });
    return BillerVerificationResult.fromCallableData(result.data);
  }

  @override
  Future<BillerVerificationResult> verifySmartcard({
    required String provider,
    required String smartcardNumber,
  }) async {
    final result = await _callables.httpsCallable('verifySmartcard').call({
      'provider': provider,
      'smartcardNumber': smartcardNumber,
    });
    return BillerVerificationResult.fromCallableData(result.data);
  }

  @override
  Future<PurchaseResult> createTransfer({
    required PurchaseAttempt attempt,
    required String pin,
  }) async {
    final transferDetails = Map<String, Object?>.from(attempt.details)
      ..remove('recipientMaskedName')
      ..remove('recipientType');
    final result = await _callables.httpsCallable('createTransfer').call({
      ...transferDetails,
      if (attempt.displayAmountKobo != null)
        'amountKobo': attempt.displayAmountKobo,
      'idempotencyKey': attempt.idempotencyKey,
      'pin': pin,
    });
    return PurchaseResult.fromCallableData(result.data);
  }

  @override
  Future<int> devCreditWallet({required int amountKobo}) async {
    if (!kDebugMode || !useFirebaseEmulators) {
      throw StateError(
        'Test wallet funding is available only in the emulator.',
      );
    }
    final result = await _callables.httpsCallable('devCreditWallet').call({
      'amountKobo': amountKobo,
    });
    if (result.data is! Map || (result.data as Map)['balanceKobo'] is! int) {
      throw StateError('Test funding returned an invalid wallet balance.');
    }
    return (result.data as Map)['balanceKobo'] as int;
  }
}
