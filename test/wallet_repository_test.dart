import 'package:flutter_test/flutter_test.dart';
import 'package:hsk_data/main.dart';

class _FakeWalletRepository implements WalletRepository {
  @override
  Future<List<CatalogItem>> getCatalog() async => const [
    CatalogItem(
      id: 'data-mtn-1gb',
      network: 'mtn',
      service: 'data',
      planCode: 'mtn-1gb',
      name: 'MTN 1 GB',
      validity: '30 days',
      priceKobo: 100000,
      active: true,
    ),
  ];

  @override
  Future<WalletSummary> getWalletSummary() async {
    return const WalletSummary(
      balanceKobo: 250000,
      totalInKobo: 500000,
      totalOutKobo: 250000,
    );
  }
}

class _FakeTransactionRepository implements TransactionRepository {
  int calls = 0;

  @override
  Future<TransactionPage> listTransactions({
    String? cursor,
    String? status,
    int pageSize = 20,
  }) async {
    calls += 1;
    if (cursor == null) {
      return TransactionPage(
        transactions: [
          WalletTransaction(
            id: 'transaction-1',
            service: 'airtime',
            status: status ?? 'success',
            amountKobo: 10000,
            feeKobo: 0,
            details: const {'network': 'mtn'},
            providerReference: 'mock-ref-1',
            failureReason: null,
            createdAt: DateTime.utc(2026, 10, 23),
            updatedAt: DateTime.utc(2026, 10, 23),
          ),
        ],
        nextCursor: 'cursor-2',
      );
    }
    return const TransactionPage(transactions: [], nextCursor: null);
  }
}

void main() {
  test(
    'wallet controller loads summary, catalog, and transactions together',
    () async {
      final transactionRepository = _FakeTransactionRepository();
      final controller = WalletController(
        walletRepository: _FakeWalletRepository(),
        transactionRepository: transactionRepository,
      );
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.summary?.balanceKobo, 250000);
      expect(controller.summary?.totalInKobo, 500000);
      expect(controller.catalog.single.planCode, 'mtn-1gb');
      expect(controller.transactions.single.id, 'transaction-1');
      expect(controller.summaryError, isNull);
      expect(controller.catalogError, isNull);
      expect(controller.transactionsError, isNull);
      expect(controller.summaryLoading, isFalse);
      expect(controller.catalogLoading, isFalse);
      expect(controller.transactionsLoading, isFalse);

      await controller.loadNextTransactionsPage();
      expect(transactionRepository.calls, 2);
      expect(controller.transactions, hasLength(1));
      expect(controller.hasMoreTransactions, isFalse);
    },
  );

  test('wallet controller exposes load errors and allows retry', () async {
    var failSummary = true;
    final walletRepository = _ToggleWalletRepository(() => failSummary);
    final controller = WalletController(
      walletRepository: walletRepository,
      transactionRepository: _FakeTransactionRepository(),
    );
    addTearDown(controller.dispose);

    await controller.load();
    expect(controller.summary, isNull);
    expect(controller.summaryError, isA<StateError>());

    failSummary = false;
    await controller.refreshSummary();
    expect(controller.summary?.balanceKobo, 250000);
    expect(controller.summaryError, isNull);
  });

  test('callable parsers reject non-integer money amounts', () {
    expect(
      () => WalletSummary.fromCallableData({
        'balanceKobo': 10.5,
        'totalInKobo': 20,
        'totalOutKobo': 10,
      }),
      throwsStateError,
    );
  });

  test('wallet and transaction timestamps must be valid', () {
    expect(
      () => WalletTransaction.fromCallableData({
        'id': 'transaction-1',
        'service': 'airtime',
        'status': 'success',
        'amountKobo': 10000,
        'feeKobo': 0,
        'details': const {},
        'createdAt': 'not-a-date',
      }),
      throwsStateError,
    );
  });
}

class _ToggleWalletRepository implements WalletRepository {
  _ToggleWalletRepository(this.shouldFail);

  final bool Function() shouldFail;

  @override
  Future<List<CatalogItem>> getCatalog() async => const [];

  @override
  Future<WalletSummary> getWalletSummary() async {
    if (shouldFail()) throw StateError('Temporary wallet error');
    return const WalletSummary(
      balanceKobo: 250000,
      totalInKobo: 500000,
      totalOutKobo: 250000,
    );
  }
}
