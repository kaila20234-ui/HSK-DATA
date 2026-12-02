part of '../main.dart';

class WalletSummary {
  const WalletSummary({
    required this.balanceKobo,
    required this.totalInKobo,
    required this.totalOutKobo,
  });

  final int balanceKobo;
  final int totalInKobo;
  final int totalOutKobo;

  factory WalletSummary.fromCallableData(Object? value) {
    if (value is! Map) {
      throw StateError('The wallet service returned an invalid summary.');
    }
    return WalletSummary(
      balanceKobo: _requiredKobo(value['balanceKobo'], 'balance'),
      totalInKobo: _requiredKobo(
        value['totalInKobo'] ?? value['moneyInKobo'],
        'money in total',
      ),
      totalOutKobo: _requiredKobo(
        value['totalOutKobo'] ?? value['moneyOutKobo'],
        'money out total',
      ),
    );
  }
}

class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.service,
    required this.status,
    required this.amountKobo,
    required this.feeKobo,
    required this.details,
    required this.providerReference,
    this.providerToken,
    this.providerUnits,
    required this.failureReason,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String service;
  final String status;
  final int amountKobo;
  final int feeKobo;
  final Map<String, Object?> details;
  final String? providerReference;
  final String? providerToken;
  final String? providerUnits;
  final String? failureReason;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory WalletTransaction.fromCallableData(Object? value) {
    if (value is! Map) {
      throw StateError('The transaction service returned an invalid item.');
    }
    final id = value['id'] ?? value['transactionId'];
    final service = value['service'];
    final status = value['status'];
    final details = value['details'];
    if (id is! String ||
        id.isEmpty ||
        service is! String ||
        status is! String ||
        details is! Map) {
      throw StateError('The transaction service returned an invalid item.');
    }
    return WalletTransaction(
      id: id,
      service: service,
      status: status,
      amountKobo: _requiredKobo(value['amountKobo'], 'transaction amount'),
      feeKobo: _requiredKobo(value['feeKobo'], 'transaction fee'),
      details: Map<String, Object?>.from(details),
      providerReference: _optionalString(value['providerReference']),
      providerToken: _optionalString(value['providerToken']),
      providerUnits: _optionalString(value['providerUnits']),
      failureReason: _optionalString(value['failureReason']),
      createdAt: _callableDate(value['createdAt']),
      updatedAt: _callableDate(value['updatedAt']),
    );
  }
}

class CatalogItem {
  const CatalogItem({
    required this.id,
    required this.network,
    required this.service,
    required this.planCode,
    required this.name,
    required this.validity,
    required this.priceKobo,
    required this.active,
  });

  final String id;
  final String? network;
  final String service;
  final String planCode;
  final String name;
  final String validity;
  final int priceKobo;
  final bool active;

  factory CatalogItem.fromCallableData(Object? value) {
    if (value is! Map) {
      throw StateError('The catalog service returned an invalid item.');
    }
    final id = value['id'];
    final service = value['service'];
    final planCode = value['planCode'];
    final name = value['name'];
    final validity = value['validity'];
    final active = value['active'];
    final network = value['network'];
    if (id is! String ||
        id.isEmpty ||
        service is! String ||
        planCode is! String ||
        name is! String ||
        validity is! String ||
        active is! bool ||
        (network != null && network is! String)) {
      throw StateError('The catalog service returned an invalid item.');
    }
    return CatalogItem(
      id: id,
      network: network as String?,
      service: service,
      planCode: planCode,
      name: name,
      validity: validity,
      priceKobo: _requiredKobo(value['priceKobo'], 'catalog price'),
      active: active,
    );
  }
}

class TransactionPage {
  const TransactionPage({required this.transactions, required this.nextCursor});

  final List<WalletTransaction> transactions;
  final String? nextCursor;
}

abstract interface class WalletRepository {
  Future<WalletSummary> getWalletSummary();
  Future<List<CatalogItem>> getCatalog();
}

abstract interface class TransactionRepository {
  Future<TransactionPage> listTransactions({
    String? cursor,
    String? status,
    int pageSize = 20,
  });
}

class FirebaseWalletRepository implements WalletRepository {
  FirebaseWalletRepository({FirebaseFunctions? functions})
    : _functions = functions;

  final FirebaseFunctions? _functions;

  FirebaseFunctions get _callables => _functions ?? FirebaseFunctions.instance;

  @override
  Future<WalletSummary> getWalletSummary() async {
    final result = await _callables.httpsCallable('getWalletSummary').call();
    return WalletSummary.fromCallableData(result.data);
  }

  @override
  Future<List<CatalogItem>> getCatalog() async {
    final result = await _callables.httpsCallable('getCatalog').call();
    final data = result.data;
    if (data is! List) {
      throw StateError('The catalog service returned an invalid response.');
    }
    return data.map(CatalogItem.fromCallableData).toList(growable: false);
  }
}

class FirebaseTransactionRepository implements TransactionRepository {
  FirebaseTransactionRepository({FirebaseFunctions? functions})
    : _functions = functions;

  final FirebaseFunctions? _functions;

  FirebaseFunctions get _callables => _functions ?? FirebaseFunctions.instance;

  @override
  Future<TransactionPage> listTransactions({
    String? cursor,
    String? status,
    int pageSize = 20,
  }) async {
    if (pageSize < 1 || pageSize > 100) {
      throw ArgumentError.value(pageSize, 'pageSize', 'Must be from 1 to 100.');
    }
    final result = await _callables.httpsCallable('listTransactions').call({
      'cursor': cursor,
      'status': status,
      'limit': pageSize,
    });
    final data = result.data;
    if (data is! Map || data['transactions'] is! List) {
      throw StateError('The transaction service returned an invalid page.');
    }
    final rawCursor = data['nextCursor'];
    if (rawCursor != null && rawCursor is! String) {
      throw StateError('The transaction service returned an invalid cursor.');
    }
    return TransactionPage(
      transactions: (data['transactions'] as List)
          .map(WalletTransaction.fromCallableData)
          .toList(growable: false),
      nextCursor: rawCursor as String?,
    );
  }
}

int _requiredKobo(Object? value, String fieldName) {
  if (value is! int || value < 0 || value > 9007199254740991) {
    throw StateError('The service returned an invalid $fieldName in kobo.');
  }
  return value;
}

String? _optionalString(Object? value) {
  if (value == null) return null;
  if (value is! String) {
    throw StateError('The service returned an invalid text field.');
  }
  return value;
}

DateTime? _callableDate(Object? value) {
  if (value == null) return null;
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed;
    throw StateError('The service returned an invalid date.');
  }
  if (value is int) {
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }
  if (value is Map) {
    final seconds = value['seconds'] ?? value['_seconds'];
    final nanoseconds = value['nanoseconds'] ?? value['_nanoseconds'] ?? 0;
    if (seconds is int && nanoseconds is int) {
      return DateTime.fromMicrosecondsSinceEpoch(
        seconds * Duration.microsecondsPerSecond + nanoseconds ~/ 1000,
        isUtc: true,
      );
    }
  }
  throw StateError('The service returned an invalid date.');
}

String formatKoboAsNaira(int amountKobo) {
  final naira = amountKobo ~/ 100;
  final kobo = (amountKobo % 100).toString().padLeft(2, '0');
  final digits = naira.toString();
  final grouped = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) grouped.write(',');
    grouped.write(digits[index]);
  }
  return '₦$grouped.$kobo';
}

TransactionItem transactionItemFromWallet(WalletTransaction transaction) {
  final network = transaction.details['network'];
  final provider = transaction.details['provider'];
  final serviceLabel = transaction.service
      .split('_')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
  final title = [
    if (network is String && network.isNotEmpty) network.toUpperCase(),
    if (provider is String && provider.isNotEmpty) provider,
    serviceLabel,
  ].join(' ');
  final createdAt = transaction.createdAt?.toLocal();
  final subtitle = createdAt == null
      ? 'Date unavailable'
      : '${createdAt.day.toString().padLeft(2, '0')}/'
            '${createdAt.month.toString().padLeft(2, '0')}/'
            '${createdAt.year} · '
            '${createdAt.hour.toString().padLeft(2, '0')}:'
            '${createdAt.minute.toString().padLeft(2, '0')}';
  final incoming = transaction.service == 'wallet_funding';
  final status = switch (transaction.status) {
    'success' => 'Successful',
    'processing' || 'pending' => 'Pending',
    'needs_review' => 'Under review',
    'reversed' => 'Reversed',
    'failed' => 'Failed',
    _ => transaction.status,
  };
  final icon = switch (transaction.service) {
    'airtime' => Icons.phone_android_rounded,
    'data' => Icons.wifi_rounded,
    'electricity' => Icons.bolt_rounded,
    'tv' => Icons.live_tv_rounded,
    'transfer' => Icons.swap_horiz_rounded,
    _ => Icons.account_balance_wallet_rounded,
  };
  final color = switch (transaction.service) {
    'airtime' => _serviceAirtime,
    'data' => _serviceData,
    'electricity' => _serviceElectricity,
    'tv' => _serviceTelevision,
    'transfer' => _serviceTransfer,
    _ => _success,
  };
  return TransactionItem(
    title: title,
    subtitle: subtitle,
    amount:
        '${incoming ? '+' : '−'} ${formatKoboAsNaira(transaction.amountKobo)}',
    icon: icon,
    color: color,
    status: status,
    incoming: incoming,
    reference: transaction.providerReference ?? transaction.id,
    failureReason: transaction.failureReason,
    providerToken: transaction.providerToken,
    providerUnits: transaction.providerUnits,
    isPreview: false,
  );
}

class WalletController extends ChangeNotifier {
  WalletController({
    required this.walletRepository,
    required this.transactionRepository,
  });

  final WalletRepository walletRepository;
  final TransactionRepository transactionRepository;

  WalletSummary? _summary;
  Object? _summaryError;
  bool _summaryLoading = true;
  List<CatalogItem> _catalog = const [];
  Object? _catalogError;
  bool _catalogLoading = true;
  List<WalletTransaction> _transactions = const [];
  Object? _transactionsError;
  bool _transactionsLoading = true;
  bool _loadingMore = false;
  String? _nextCursor;
  String? _status;
  int _generation = 0;
  bool _disposed = false;

  WalletSummary? get summary => _summary;
  Object? get summaryError => _summaryError;
  bool get summaryLoading => _summaryLoading;
  List<CatalogItem> get catalog => List.unmodifiable(_catalog);
  Object? get catalogError => _catalogError;
  bool get catalogLoading => _catalogLoading;
  List<WalletTransaction> get transactions => List.unmodifiable(_transactions);
  Object? get transactionsError => _transactionsError;
  bool get transactionsLoading => _transactionsLoading;
  bool get loadingMore => _loadingMore;
  bool get hasMoreTransactions => _nextCursor != null;
  String? get transactionStatus => _status;

  Future<void> load() async {
    await Future.wait([
      refreshSummary(),
      refreshTransactions(status: _status),
      refreshCatalog(),
    ]);
  }

  Future<void> refreshSummary() async {
    final generation = _generation;
    _summaryLoading = true;
    _summaryError = null;
    _notifyIfActive();
    try {
      final summary = await walletRepository.getWalletSummary();
      if (generation == _generation) _summary = summary;
    } catch (error) {
      if (generation == _generation) _summaryError = error;
    } finally {
      if (generation == _generation) {
        _summaryLoading = false;
        _notifyIfActive();
      }
    }
  }

  Future<void> refreshCatalog() async {
    final generation = _generation;
    _catalogLoading = true;
    _catalogError = null;
    _notifyIfActive();
    try {
      final catalog = await walletRepository.getCatalog();
      if (generation == _generation) _catalog = catalog;
    } catch (error) {
      if (generation == _generation) _catalogError = error;
    } finally {
      if (generation == _generation) {
        _catalogLoading = false;
        _notifyIfActive();
      }
    }
  }

  Future<void> refreshTransactions({String? status}) async {
    final generation = _generation;
    _status = status;
    _transactionsLoading = true;
    _transactionsError = null;
    _nextCursor = null;
    _notifyIfActive();
    try {
      final page = await transactionRepository.listTransactions(status: status);
      if (generation == _generation) {
        _transactions = page.transactions;
        _nextCursor = page.nextCursor;
      }
    } catch (error) {
      if (generation == _generation) _transactionsError = error;
    } finally {
      if (generation == _generation) {
        _transactionsLoading = false;
        _notifyIfActive();
      }
    }
  }

  Future<void> loadNextTransactionsPage() async {
    final cursor = _nextCursor;
    if (cursor == null || _transactionsLoading || _loadingMore) return;
    final generation = _generation;
    _loadingMore = true;
    _transactionsError = null;
    _notifyIfActive();
    try {
      final page = await transactionRepository.listTransactions(
        cursor: cursor,
        status: _status,
      );
      if (generation == _generation) {
        _transactions = [..._transactions, ...page.transactions];
        _nextCursor = page.nextCursor;
      }
    } catch (error) {
      if (generation == _generation) _transactionsError = error;
    } finally {
      if (generation == _generation) {
        _loadingMore = false;
        _notifyIfActive();
      }
    }
  }

  Future<void> refreshAfterMutation() async {
    await Future.wait([refreshSummary(), refreshTransactions(status: _status)]);
  }

  void clear() {
    _generation += 1;
    _summary = null;
    _summaryError = null;
    _summaryLoading = false;
    _catalog = const [];
    _catalogError = null;
    _catalogLoading = false;
    _transactions = const [];
    _transactionsError = null;
    _transactionsLoading = false;
    _loadingMore = false;
    _nextCursor = null;
    _status = null;
    _notifyIfActive();
  }

  void _notifyIfActive() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class WalletDataError extends StatelessWidget {
  const WalletDataError({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: AppSpacing.x2),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.x2),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class WalletDataShimmer extends StatelessWidget {
  const WalletDataShimmer({super.key, this.itemCount = 3});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Column(
        children: [
          ShimmerBox(width: double.infinity, height: 104),
          for (var index = 0; index < itemCount; index++) ...[
            const SizedBox(height: AppSpacing.x3),
            ShimmerBox(width: double.infinity, height: 62),
          ],
        ],
      ),
    );
  }
}
