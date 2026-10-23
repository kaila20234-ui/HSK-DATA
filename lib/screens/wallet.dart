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

  Widget _walletPage() {
    return _pageScaffold(
      title: 'Your wallet',
      subtitle: 'A simple overview of your wallet.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Hero(
            tag: 'wallet-balance-card',
            child: _balanceCard(walletActions: true),
          ),
          const SizedBox(height: AppSpacing.x4),
          _walletSummary(),
          const SizedBox(height: AppSpacing.x6),
          const SectionHeader(title: 'Recent activity'),
          const SizedBox(height: AppSpacing.x1),
          ..._HskDataShellState._transactions.map(_transactionTile),
          const SizedBox(height: AppSpacing.x3),
          _demoFootnote(),
        ],
      ),
    );
  }

  Widget _walletSummary() {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: _summaryAmount(
              icon: Icons.south_west_rounded,
              label: 'Money in',
              amount: '₦10,000',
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
              label: 'Money out',
              amount: '₦3,000',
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
