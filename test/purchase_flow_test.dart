import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hsk_data/main.dart';
import 'package:hsk_data/data/vtpass_sandbox_phones.dart';

class _PinRepository implements PinRepository {
  @override
  Future<void> clear() async {}

  @override
  Future<bool> hasPin() async => true;

  @override
  Future<void> savePin(String pin) async {}

  @override
  Future<void> changePin({
    required String currentPin,
    required String newPin,
  }) async {}

  @override
  Future<bool> verifyPin(String pin) async => true;
}

class _PurchaseRepository implements PurchaseRepository {
  final firstResult = Completer<PurchaseResult>();
  final attempts = <String>[];
  String nextStatus = 'pending';
  int meterVerificationCalls = 0;
  int smartcardVerificationCalls = 0;

  @override
  Future<PurchaseResult> createPurchase({
    required PurchaseAttempt attempt,
    required String pin,
  }) {
    attempts.add(attempt.idempotencyKey);
    if (attempts.length == 1) return firstResult.future;
    return Future.value(
      PurchaseResult(
        transactionId: 'txn-1',
        status: nextStatus,
        amountKobo: 25000,
        reference: 'mock-ref-1',
        createdAt: DateTime.utc(2026, 10, 23, 10),
        failureReason: nextStatus == 'failed' ? 'Mock provider failure' : null,
      ),
    );
  }

  @override
  Future<PurchaseResult> createTransfer({
    required PurchaseAttempt attempt,
    required String pin,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<int> devCreditWallet({required int amountKobo}) {
    throw UnimplementedError();
  }

  @override
  Future<RecipientLookupResult> lookupRecipient(String accountNumber) {
    throw UnimplementedError();
  }

  @override
  Future<BillerVerificationResult> verifyMeter({
    required String provider,
    required String meterNumber,
    required String meterType,
  }) async {
    meterVerificationCalls += 1;
    return const BillerVerificationResult(maskedName: 'T**** M****');
  }

  @override
  Future<BillerVerificationResult> verifySmartcard({
    required String provider,
    required String smartcardNumber,
  }) async {
    smartcardVerificationCalls += 1;
    return const BillerVerificationResult(maskedName: 'T**** M****');
  }
}

void main() {
  test(
    'sandbox scenario phones require the flag and are disabled in release',
    () {
      for (final phone in [
        '08011111111',
        '201000000000',
        '500000000000',
        '400000000000',
        '300000000000',
      ]) {
        expect(
          isAllowedVtpassSandboxScenarioPhone(
            phone,
            allowSandboxTestPhones: false,
            isReleaseBuild: false,
          ),
          isFalse,
        );
        expect(
          isAllowedVtpassSandboxScenarioPhone(
            phone,
            allowSandboxTestPhones: true,
            isReleaseBuild: false,
          ),
          isTrue,
        );
        expect(
          isAllowedVtpassSandboxScenarioPhone(
            phone,
            allowSandboxTestPhones: true,
            isReleaseBuild: true,
          ),
          isFalse,
        );
      }
      expect(
        isAllowedVtpassSandboxScenarioPhone(
          '999000000000',
          allowSandboxTestPhones: true,
          isReleaseBuild: false,
        ),
        isFalse,
      );
      for (final phone in [
        '08011111111',
        '201000000000',
        '500000000000',
        '400000000000',
        '300000000000',
      ]) {
        expect(
          isValidPurchasePhone(phone),
          isAllowedVtpassSandboxScenarioPhone(phone),
        );
      }
      expect(isValidPurchasePhone('080 1234 5678'), isTrue);
    },
  );

  testWidgets('electricity purchase verifies the meter before PIN or payment', (
    tester,
  ) async {
    final repository = _PurchaseRepository();
    final attempt = PurchaseAttempt(
      service: 'electricity',
      details: const {
        'provider': 'ikeja',
        'meterNumber': '1111111111111',
        'meterType': 'Prepaid',
      },
      displayAmountKobo: 250000,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PurchaseFlowScreen(
          attempt: attempt,
          repository: repository,
          pinRepository: _PinRepository(),
          isTransfer: false,
          onCompleted: () async {},
        ),
      ),
    );

    await tester.tap(find.text('Continue to PIN'));
    await tester.pumpAndSettle();

    expect(repository.meterVerificationCalls, 1);
    expect(repository.attempts, isEmpty);
    expect(find.text('Verified customer'), findsOneWidget);
    expect(find.text('T**** M****'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'purchase displays pending state and reuses idempotency key on retry',
    (tester) async {
      final repository = _PurchaseRepository();
      final attempt = PurchaseAttempt(
        service: 'airtime',
        details: const {'network': 'mtn', 'phone': '08012345678'},
        displayAmountKobo: 25000,
        idempotencyKey: 'purchase-attempt-fixed',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: PurchaseFlowScreen(
            attempt: attempt,
            repository: repository,
            pinRepository: _PinRepository(),
            isTransfer: false,
            onCompleted: () async {},
          ),
        ),
      );

      await tester.tap(find.text('Continue to PIN'));
      await tester.pumpAndSettle();
      for (final digit in ['1', '2', '3', '4']) {
        await tester.tap(find.widgetWithText(TextButton, digit));
        await tester.pump();
      }
      await tester.pump();
      expect(find.text('Processing securely…'), findsOneWidget);

      repository.firstResult.complete(
        PurchaseResult(
          transactionId: 'txn-1',
          status: 'pending',
          amountKobo: 25000,
          reference: 'mock-ref-1',
          createdAt: DateTime.utc(2026, 10, 23, 10),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Transaction pending'), findsOneWidget);
      expect(
        find.text("We're confirming this transaction. Your money is safe."),
        findsOneWidget,
      );
      expect(find.text('mock-ref-1'), findsOneWidget);

      await tester.tap(find.text('Retry this attempt'));
      await tester.pumpAndSettle();
      for (final digit in ['4', '3', '2', '1']) {
        await tester.tap(find.widgetWithText(TextButton, digit));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(repository.attempts, [
        'purchase-attempt-fixed',
        'purchase-attempt-fixed',
      ]);
      expect(find.text('Transaction pending'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed purchase shows the refund confirmation', (tester) async {
    final repository = _PurchaseRepository();
    final attempt = PurchaseAttempt(
      service: 'airtime',
      details: const {'network': 'mtn', 'phone': '08012345678'},
      displayAmountKobo: 25000,
      idempotencyKey: 'purchase-failed-attempt',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PurchaseFlowScreen(
          attempt: attempt,
          repository: repository,
          pinRepository: _PinRepository(),
          isTransfer: false,
          onCompleted: () async {},
        ),
      ),
    );
    await tester.tap(find.text('Continue to PIN'));
    await tester.pumpAndSettle();
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.widgetWithText(TextButton, digit));
      await tester.pump();
    }
    repository.firstResult.complete(
      PurchaseResult(
        transactionId: 'txn-failed',
        status: 'failed',
        amountKobo: 25000,
        reference: 'mock-failed-1',
        createdAt: DateTime.utc(2026, 10, 23),
        failureReason: 'Mock provider failure',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Transaction failed'), findsOneWidget);
    expect(
      find.text('A refund has been issued to your wallet.'),
      findsOneWidget,
    );
    expect(find.text('Mock provider failure'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('successful purchase shows its receipt', (tester) async {
    final repository = _PurchaseRepository();
    final attempt = PurchaseAttempt(
      service: 'airtime',
      details: const {'network': 'mtn', 'phone': '08012345678'},
      displayAmountKobo: 25000,
      idempotencyKey: 'purchase-success-attempt',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PurchaseFlowScreen(
          attempt: attempt,
          repository: repository,
          pinRepository: _PinRepository(),
          isTransfer: false,
          onCompleted: () async {},
        ),
      ),
    );
    await tester.tap(find.text('Continue to PIN'));
    await tester.pumpAndSettle();
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.widgetWithText(TextButton, digit));
      await tester.pump();
    }
    repository.firstResult.complete(
      PurchaseResult(
        transactionId: 'txn-success',
        status: 'success',
        amountKobo: 25000,
        reference: 'mock-success-1',
        createdAt: DateTime.utc(2026, 10, 23),
        providerToken: '1234-5678-90',
        providerUnits: '13.3 kWh',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Transaction successful'), findsOneWidget);
    expect(find.text('mock-success-1'), findsOneWidget);
    expect(find.text('1234-5678-90'), findsOneWidget);
    expect(find.text('13.3 kWh'), findsOneWidget);
    expect(find.text('₦250.00'), findsOneWidget);
    expect(find.text('success'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
