import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hsk_data/main.dart';

class _ProfileRepository implements ProfileRepository {
  @override
  Future<ProfileDetails> getProfile() async => const ProfileDetails(
    fullName: 'Emulator User',
    accountNumber: '1234567890',
  );

  @override
  Future<ProfileDetails> updateProfile(ProfileDetails details) async => details;
}

class _WalletRepository implements WalletRepository {
  @override
  Future<List<CatalogItem>> getCatalog() async => const [
    CatalogItem(
      id: 'airtime-mtn-100',
      network: 'mtn',
      service: 'airtime',
      planCode: '100',
      name: 'MTN ₦100 airtime',
      validity: 'Instant',
      priceKobo: 10000,
      active: true,
    ),
    CatalogItem(
      id: 'data-mtn-2gb',
      network: 'mtn',
      service: 'data',
      planCode: 'mtn-2gb-30d',
      name: 'MTN 2 GB',
      validity: '30 days',
      priceKobo: 500000,
      active: true,
    ),
  ];

  @override
  Future<WalletSummary> getWalletSummary() async => const WalletSummary(
    balanceKobo: 250000,
    totalInKobo: 500000,
    totalOutKobo: 200000,
  );
}

class _TransactionRepository implements TransactionRepository {
  @override
  Future<TransactionPage> listTransactions({
    String? cursor,
    String? status,
    int pageSize = 20,
  }) async => TransactionPage(
    transactions: const [
      WalletTransaction(
        id: 'transaction-42',
        service: 'airtime',
        status: 'success',
        amountKobo: 10000,
        feeKobo: 0,
        details: {'network': 'mtn'},
        providerReference: 'mock-airtime-42',
        failureReason: null,
        createdAt: null,
        updatedAt: null,
      ),
    ],
    nextCursor: null,
  );
}

void main() {
  testWidgets('real Home, Wallet, Activity, and data plans use callable data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final walletController = WalletController(
      walletRepository: _WalletRepository(),
      transactionRepository: _TransactionRepository(),
    );
    final profileController = ProfileController(
      repository: _ProfileRepository(),
    );
    await profileController.load();
    await walletController.load();
    await tester.pumpWidget(
      MaterialApp(
        home: HskDataShell(
          isPreview: false,
          walletController: walletController,
          profileController: profileController,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('DEMO WALLET'), findsNothing);
    expect(find.text('₦24,500.00'), findsNothing);
    expect(
      find.text('Sample data · Payments are not connected yet'),
      findsNothing,
    );
    expect(find.text('MTN Airtime'), findsAtLeastNWidgets(1));
    expect(walletController.summary?.balanceKobo, 250000);

    expect(
      walletController.catalog
          .singleWhere((item) => item.service == 'data')
          .priceKobo,
      500000,
    );
    expect(find.textContaining('Sample plans'), findsNothing);

    await tester.tap(find.text('Wallet').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(walletController.summary?.totalInKobo, 500000);
    expect(walletController.summary?.totalOutKobo, 200000);
    expect(find.text('MTN Airtime'), findsAtLeastNWidgets(1));
    expect(find.text('DEMO WALLET'), findsNothing);

    await tester.tap(find.text('Activity').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('MTN Airtime'), findsAtLeastNWidgets(1));
    expect(find.text('transaction-42'), findsNothing);
    expect(
      find.text('Sample transactions are for preview only.'),
      findsNothing,
    );

    expect(tester.takeException(), isNull);
  });
}
