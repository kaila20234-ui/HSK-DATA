part of '../main.dart';

mixin _WalletScreen on State<HskDataShell> {
  Widget _pageScaffold({
    required String title,
    required String subtitle,
    required Widget child,
  });
  Widget _balanceCard({bool walletActions = false});
  Widget _transactionTile(TransactionItem transaction);
  Widget _demoFootnote();
  WalletController get _walletController;
  PurchaseRepository get _purchaseRepository;
  @override
  HskDataShell get widget;
  bool _isFundingTestWallet = false;

  Widget _walletPage() {
    final l10n = _appL10n(context);
    return _pageScaffold(
      title: l10n.walletTitle,
      subtitle: l10n.walletSubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Hero(
            tag: 'wallet-balance-card',
            child: _balanceCard(walletActions: true),
          ),
          if (kDebugMode && useFirebaseEmulators && !widget.isPreview) ...[
            const SizedBox(height: AppSpacing.x3),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _isFundingTestWallet ? null : _addEmulatorFunds,
                icon: _isFundingTestWallet
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.science_outlined),
                label: const Text('Add test funds (emulator)'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.x4),
          if (widget.isPreview)
            _walletSummary(totalInKobo: 1000000, totalOutKobo: 300000)
          else if (_walletController.summaryLoading &&
              _walletController.summary == null)
            const WalletDataShimmer(itemCount: 1)
          else if (_walletController.summaryError != null &&
              _walletController.summary == null)
            WalletDataError(
              message: 'Could not load your wallet summary.',
              onRetry: _walletController.refreshSummary,
            )
          else if (_walletController.summary case final summary?)
            _walletSummary(
              totalInKobo: summary.totalInKobo,
              totalOutKobo: summary.totalOutKobo,
            ),
          const SizedBox(height: AppSpacing.x6),
          SectionHeader(title: l10n.recentActivity),
          const SizedBox(height: AppSpacing.x1),
          if (widget.isPreview)
            ..._HskDataShellState._transactions.map(_transactionTile)
          else if (_walletController.transactionsLoading &&
              _walletController.transactions.isEmpty)
            const WalletDataShimmer(itemCount: 2)
          else if (_walletController.transactionsError != null &&
              _walletController.transactions.isEmpty)
            WalletDataError(
              message: 'Could not load recent activity.',
              onRetry: _walletController.refreshTransactions,
            )
          else if (_walletController.transactions.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.x4),
              child: Text(l10n.noTransactions),
            )
          else
            ..._walletController.transactions
                .take(3)
                .map(
                  (transaction) =>
                      _transactionTile(transactionItemFromWallet(transaction)),
                ),
          const SizedBox(height: AppSpacing.x3),
          if (widget.isPreview) _demoFootnote(),
        ],
      ),
    );
  }

  Future<void> _addEmulatorFunds() async {
    setState(() => _isFundingTestWallet = true);
    try {
      await _purchaseRepository.devCreditWallet(amountKobo: 100000);
      await _walletController.refreshAfterMutation();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Added ₦1,000 test funds.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not add test funds: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isFundingTestWallet = false);
    }
  }

  Widget _walletSummary({required int totalInKobo, required int totalOutKobo}) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: _summaryAmount(
              icon: Icons.south_west_rounded,
              label: _appL10n(context).moneyIn,
              amount: formatKoboAsNaira(totalInKobo),
              color: _success,
            ),
          ),
          Container(
            width: AppSize.dividerThickness,
            height: AppSize.walletSummaryDivider,
            color: scheme.outlineVariant,
          ),
          Expanded(
            child: _summaryAmount(
              icon: Icons.north_east_rounded,
              label: _appL10n(context).moneyOut,
              amount: formatKoboAsNaira(totalOutKobo),
              color: scheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryAmount({
    required IconData icon,
    required String label,
    required String amount,
    required Color color,
  }) {
    return Column(
      children: [
        Icon(icon, color: color, size: AppSize.mediumIcon),
        const SizedBox(height: AppSpacing.x1),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpacing.x1),
        Text(
          amount,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: color),
        ),
      ],
    );
  }
}
