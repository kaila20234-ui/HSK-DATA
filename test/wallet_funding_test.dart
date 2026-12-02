import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hsk_data/main.dart';

class _FakeFundingRepository implements WalletFundingRepository {
  final attempts = <WalletFundingAttempt>[];
  final references = <String>[];
  bool initializationFails = false;
  bool verificationResult = true;
  int verificationCalls = 0;

  @override
  Future<WalletFundingInitialization> initializeWalletFunding({
    required WalletFundingAttempt attempt,
  }) async {
    attempts.add(attempt);
    if (initializationFails) {
      initializationFails = false;
      throw StateError('Temporary network error');
    }
    return WalletFundingInitialization(
      reference: 'funding-reference-${attempts.length}',
      authorizationUrl: Uri.parse('https://checkout.paystack.com/example'),
      accessCode: 'access-code',
    );
  }

  @override
  Future<bool> verifyWalletFunding({required String reference}) async {
    references.add(reference);
    verificationCalls += 1;
    return verificationResult;
  }
}

class _FakeCheckoutLauncher implements WalletFundingCheckoutLauncher {
  final openedUrls = <Uri>[];
  bool openResult = true;

  @override
  Future<bool> open(Uri authorizationUrl) async {
    openedUrls.add(authorizationUrl);
    return openResult;
  }
}

Future<void> _pumpAddMoneyScreen(
  WidgetTester tester, {
  required _FakeFundingRepository repository,
  required _FakeCheckoutLauncher launcher,
  required Future<void> Function() onFundingConfirmed,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: AddMoneyScreen(
        repository: repository,
        checkoutLauncher: launcher,
        onFundingConfirmed: onFundingConfirmed,
      ),
    ),
  );
}

void main() {
  test('funding attempts create unique keys and retain a key for retries', () {
    final firstAttempt = WalletFundingAttempt(amountKobo: 25_000);
    final retry = firstAttempt;
    final nextAttempt = WalletFundingAttempt(amountKobo: 25_000);

    expect(firstAttempt.idempotencyKey, isNotEmpty);
    expect(retry.idempotencyKey, firstAttempt.idempotencyKey);
    expect(nextAttempt.idempotencyKey, isNot(firstAttempt.idempotencyKey));
  });

  testWidgets(
    'valid amount opens Paystack and refreshes after confirmed return',
    (tester) async {
      final repository = _FakeFundingRepository();
      final launcher = _FakeCheckoutLauncher();
      var refreshCount = 0;
      await _pumpAddMoneyScreen(
        tester,
        repository: repository,
        launcher: launcher,
        onFundingConfirmed: () async {
          refreshCount += 1;
        },
      );

      await tester.enterText(
        find.byKey(const ValueKey('wallet-funding-amount')),
        '250.50',
      );
      await tester.tap(find.text('Continue to Paystack'));
      await tester.pumpAndSettle();

      expect(repository.attempts, hasLength(1));
      expect(repository.attempts.single.amountKobo, 25_050);
      expect(launcher.openedUrls, [
        Uri.parse('https://checkout.paystack.com/example'),
      ]);
      expect(
        find.textContaining('Payment is pending confirmation'),
        findsOneWidget,
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(repository.references, ['funding-reference-1']);
      expect(refreshCount, 1);
      expect(
        find.text('Payment confirmed. Your wallet is updated.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'amount outside server bounds is rejected before initialization',
    (tester) async {
      final repository = _FakeFundingRepository();
      await _pumpAddMoneyScreen(
        tester,
        repository: repository,
        launcher: _FakeCheckoutLauncher(),
        onFundingConfirmed: () async {},
      );

      await tester.enterText(
        find.byKey(const ValueKey('wallet-funding-amount')),
        '100000.01',
      );
      await tester.tap(find.text('Continue to Paystack'));
      await tester.pump();

      expect(repository.attempts, isEmpty);
      expect(
        find.text('Enter an amount from ₦100 to ₦100,000.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'retry after initialization error reuses the same idempotency key',
    (tester) async {
      final repository = _FakeFundingRepository()..initializationFails = true;
      final launcher = _FakeCheckoutLauncher();
      await _pumpAddMoneyScreen(
        tester,
        repository: repository,
        launcher: launcher,
        onFundingConfirmed: () async {},
      );

      await tester.enterText(
        find.byKey(const ValueKey('wallet-funding-amount')),
        '100',
      );
      await tester.tap(find.text('Continue to Paystack'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Could not start wallet funding'),
        findsOneWidget,
      );

      await tester.tap(find.text('Continue to Paystack'));
      await tester.pumpAndSettle();

      expect(repository.attempts, hasLength(2));
      expect(
        repository.attempts[1].idempotencyKey,
        repository.attempts[0].idempotencyKey,
      );
      expect(launcher.openedUrls, hasLength(1));
    },
  );

  testWidgets(
    'unconfirmed verification stays pending and does not refresh wallet',
    (tester) async {
      final repository = _FakeFundingRepository()..verificationResult = false;
      var refreshCount = 0;
      await _pumpAddMoneyScreen(
        tester,
        repository: repository,
        launcher: _FakeCheckoutLauncher(),
        onFundingConfirmed: () async {
          refreshCount += 1;
        },
      );

      await tester.enterText(
        find.byKey(const ValueKey('wallet-funding-amount')),
        '100',
      );
      await tester.tap(find.text('Continue to Paystack'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check payment status'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Payment is pending confirmation'),
        findsOneWidget,
      );
      expect(refreshCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
