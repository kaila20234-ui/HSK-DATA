part of '../main.dart';

mixin _ActivityScreen on State<HskDataShell> {
  String _activityFilter = 'All';

  Widget _activityPage() {
    final filters = ['All', 'Successful', 'Pending', 'Failed'];
    final transactions = _HskDataShellState._transactions.where((transaction) {
      return _activityFilter == 'All' ||
          transaction.status.toLowerCase() == _activityFilter.toLowerCase();
    }).toList();
    return _pageScaffold(
      title: 'Activity',
      subtitle: 'Your money movement, all in one place.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                    'Sample transactions are for preview only.',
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
                final selected = _activityFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.x2),
                  child: GlowEffect(
                    color: Theme.of(context).colorScheme.primary,
                    intensity: 0.28,
                    mode: selected ? GlowMode.selected : GlowMode.onPress,
                    radius: BorderRadius.circular(AppRadius.pill),
                    child: ShineEffect(
                      triggerMode: ShineTriggerMode.onPress,
                      triggerKey: selected ? filter : null,
                      radius: BorderRadius.circular(AppRadius.pill),
                      child: FilterChip(
                        label: Text(filter),
                        selected: selected,
                        showCheckmark: false,
                        onSelected: (_) =>
                            setState(() => _activityFilter = filter),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: AppSpacing.x4),
          if (transactions.isEmpty)
            _emptyActivityState()
          else ...[
            for (final group in ['Today', 'Yesterday', 'Earlier'])
              if (transactions.any(
                (transaction) => _activityGroup(transaction) == group,
              )) ...[
                Text(group, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: AppSpacing.x1),
                ...transactions
                    .where(
                      (transaction) => _activityGroup(transaction) == group,
                    )
                    .map(
                      (transaction) =>
                          AnimatedEntry(child: _transactionTile(transaction)),
                    ),
                const SizedBox(height: AppSpacing.x3),
              ],
          ],
        ],
      ),
    );
  }

  String _activityGroup(TransactionItem transaction) {
    if (transaction.subtitle.startsWith('Today')) return 'Today';
    if (transaction.subtitle.startsWith('Yesterday')) return 'Yesterday';
    return 'Earlier';
  }

  Widget _emptyActivityState() {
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
              'No ${_activityFilter.toLowerCase()} activity',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.x1),
            Text(
              'Try another filter to see your sample activity.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _pageScaffold({
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return SingleChildScrollView(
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
              _detailRow(
                'Reference',
                'DEMO-${transaction.title.hashCode.abs()}',
              ),
              const SizedBox(height: AppSpacing.x3),
              Text(
                'Sample transaction. No real payment was made.',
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
