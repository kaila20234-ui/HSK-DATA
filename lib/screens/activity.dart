part of '../main.dart';

mixin _ActivityScreen on State<HskDataShell> {
  String _activityFilter = 'all';
  WalletController get _walletController;
  @override
  HskDataShell get widget;

  Widget _activityPage() {
    final l10n = _appL10n(context);
    final filters = <(String, String)>[
      ('all', l10n.filterAll),
      ('success', l10n.filterSuccessful),
      ('processing', l10n.filterPending),
      ('failed', l10n.filterFailed),
      ('reversed', l10n.filterReversed),
      ('needs_review', l10n.filterUnderReview),
    ];
    final sampleTransactions = widget.isPreview
        ? _HskDataShellState._transactions.where((transaction) {
            return _activityFilter == 'all' ||
                transaction.status.toLowerCase() ==
                    _activityStatusLabel(_activityFilter).toLowerCase();
          }).toList()
        : const <TransactionItem>[];
    final transactions = widget.isPreview
        ? sampleTransactions
        : _walletController.transactions
              .map(transactionItemFromWallet)
              .toList();
    return _activityScaffold(
      title: l10n.activityTitle,
      subtitle: l10n.activitySubtitle,
      onRefresh: widget.isPreview
          ? null
          : () => _walletController.refreshTransactions(
              status: _activityStatusValue(_activityFilter),
            ),
      onEndReached: widget.isPreview
          ? null
          : _walletController.loadNextTransactionsPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.isPreview)
            AppCard(
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: Text(
                      l10n.sampleTransactionsPreview,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.x4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: filters.map((filter) {
                final selected = _activityFilter == filter.$1;
                return Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.x2),
                  child: GlowEffect(
                    color: Theme.of(context).colorScheme.primary,
                    intensity: 0.28,
                    mode: selected ? GlowMode.selected : GlowMode.onPress,
                    radius: BorderRadius.circular(AppRadius.pill),
                    child: ShineEffect(
                      triggerMode: ShineTriggerMode.onPress,
                      triggerKey: selected ? filter.$1 : null,
                      radius: BorderRadius.circular(AppRadius.pill),
                      child: FilterChip(
                        label: Text(filter.$2),
                        selected: selected,
                        showCheckmark: false,
                        onSelected: (_) {
                          setState(() => _activityFilter = filter.$1);
                          if (!widget.isPreview) {
                            unawaited(
                              _walletController.refreshTransactions(
                                status: _activityStatusValue(filter.$1),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: AppSpacing.x4),
          if (!widget.isPreview &&
              _walletController.transactionsLoading &&
              transactions.isEmpty)
            const WalletDataShimmer(itemCount: 4)
          else if (!widget.isPreview &&
              _walletController.transactionsError != null &&
              transactions.isEmpty)
            WalletDataError(
              message: 'Could not load your activity.',
              onRetry: () => _walletController.refreshTransactions(
                status: _activityStatusValue(_activityFilter),
              ),
            )
          else if (transactions.isEmpty)
            _emptyActivityState()
          else ...[
            ...transactions.map(
              (transaction) =>
                  AnimatedEntry(child: _transactionTile(transaction)),
            ),
            if (!widget.isPreview &&
                _walletController.transactionsError != null)
              WalletDataError(
                message: 'Could not load more activity.',
                onRetry: _walletController.loadNextTransactionsPage,
              )
            else if (!widget.isPreview && _walletController.hasMoreTransactions)
              Center(
                child: TextButton(
                  onPressed: _walletController.loadingMore
                      ? null
                      : _walletController.loadNextTransactionsPage,
                  child: Text(
                    _walletController.loadingMore
                        ? l10n.loading
                        : l10n.loadMore,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  String? _activityStatusValue(String filter) => switch (filter) {
    'success' => 'success',
    'processing' => 'processing',
    'failed' => 'failed',
    'reversed' => 'reversed',
    'needs_review' => 'needs_review',
    _ => null,
  };

  String _activityStatusLabel(String status) {
    final l10n = _appL10n(context);
    return switch (status) {
      'success' => l10n.filterSuccessful,
      'processing' => l10n.filterPending,
      'failed' => l10n.filterFailed,
      'reversed' => l10n.filterReversed,
      'needs_review' => l10n.filterUnderReview,
      _ => l10n.filterAll,
    };
  }

  Widget _emptyActivityState() {
    final l10n = _appL10n(context);
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.x4,
        vertical: AppSpacing.x8,
      ),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: AppSize.emptyStateIcon,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.x3),
            Text(
              l10n.noFilteredActivity(
                _activityStatusLabel(_activityFilter).toLowerCase(),
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.x1),
            Text(
              widget.isPreview
                  ? l10n.tryAnotherFilter
                  : l10n.transactionsWillAppear,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _activityScaffold({
    required String title,
    required String subtitle,
    required Widget child,
    Future<void> Function()? onRefresh,
    Future<void> Function()? onEndReached,
  }) {
    if (onRefresh == null && onEndReached == null) {
      return _pageScaffold(title: title, subtitle: subtitle, child: child);
    }
    final scrollView = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (onEndReached != null &&
            notification is ScrollUpdateNotification &&
            notification.metrics.extentAfter < 180) {
          unawaited(onEndReached());
        }
        return false;
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.x4,
          AppSpacing.x6,
          AppSpacing.x4,
          AppSpacing.x8,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.x1),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: AppSpacing.x6),
            child,
          ],
        ),
      ),
    );
    return onRefresh == null
        ? scrollView
        : RefreshIndicator(onRefresh: onRefresh, child: scrollView);
  }

  Widget _pageScaffold({
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.x4,
        AppSpacing.x6,
        AppSpacing.x4,
        AppSpacing.x8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.x1),
          Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: AppSpacing.x6),
          child,
        ],
      ),
    );
  }

  Widget _transactionTile(TransactionItem transaction) {
    return TransactionTile(
      transaction: transaction,
      onTap: () => _showTransactionDetails(transaction),
    );
  }

  void _showTransactionDetails(TransactionItem transaction) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x6,
            AppSpacing.x2,
            AppSpacing.x6,
            AppSpacing.x6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                transaction.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.x4),
              _detailRow('Amount', transaction.amount),
              _detailRow('Date', transaction.subtitle),
              _detailRow('Status', transaction.status),
              if (transaction.providerToken != null)
                _detailRow('Electricity token', transaction.providerToken!),
              if (transaction.providerUnits != null)
                _detailRow('Units', transaction.providerUnits!),
              _detailRow(
                'Reference',
                transaction.reference ??
                    'DEMO-${transaction.title.hashCode.abs()}',
              ),
              const SizedBox(height: AppSpacing.x3),
              Text(
                transaction.isPreview
                    ? 'Sample transaction. No real payment was made.'
                    : transaction.failureReason ?? 'Transaction receipt.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.x2),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Text(value, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}
