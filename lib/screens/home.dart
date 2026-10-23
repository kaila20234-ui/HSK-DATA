part of '../main.dart';

mixin _HomeScreen on State<HskDataShell> {
  @override
  HskDataShell get widget;

  ProfileController get _profileController;
  set _selectedTab(int value);
  bool get _balanceVisible;
  set _balanceVisible(bool value);

  // The data-plan flow can pass a selected plan into the service form.
  // ignore: unused_element_parameter
  void _openService(_Service service, {_DataPlan? initialPlan});
  Future<void> _openDataPlans();
  Widget _transactionTile(TransactionItem transaction);

  Widget _homePage() {
    final scheme = Theme.of(context).colorScheme;
    return CustomScrollView(
      key: const ValueKey('home'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x4,
            AppSpacing.x4,
            AppSpacing.x4,
            AppSpacing.x8,
          ),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              AnimatedEntry(child: _homeHeader()),
              const SizedBox(height: AppSpacing.x6),
              AnimatedEntry(
                delay: const Duration(milliseconds: 40),
                child: Hero(tag: 'wallet-balance-card', child: _balanceCard()),
              ),
              const SizedBox(height: AppSpacing.x6),
              const SectionHeader(title: 'Quick actions'),
              const SizedBox(height: AppSpacing.x2),
              _quickActions(),
              const SizedBox(height: AppSpacing.x6),
              const SectionHeader(title: 'What do you need today?'),
              const SizedBox(height: AppSpacing.x3),
              _serviceGrid(),
              const SizedBox(height: AppSpacing.x6),
              _promotionBanner(scheme),
              const SizedBox(height: AppSpacing.x6),
              SectionHeader(
                title: 'Recent activity',
                action: 'See all',
                onAction: () => setState(() => _selectedTab = 1),
              ),
              const SizedBox(height: AppSpacing.x1),
              ..._HskDataShellState._transactions
                  .take(2)
                  .toList()
                  .asMap()
                  .entries
                  .map(
                    (entry) => AnimatedEntry(
                      delay: Duration(milliseconds: 60 * entry.key),
                      child: _transactionTile(entry.value),
                    ),
                  ),
              const SizedBox(height: AppSpacing.x3),
              _demoFootnote(),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _homeHeader() {
    final scheme = Theme.of(context).colorScheme;
    final fullName = _profileController.profile?.fullName.trim() ?? '';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _greeting(),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.x1),
              Text(
                'Hello${fullName.isEmpty ? '' : ', $fullName'} 👋',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ),
        ),
        EffectButton(
          color: scheme.primary,
          glowIntensity: 0.18,
          shineMode: ShineTriggerMode.onPress,
          child: IconButton.filledTonal(
            onPressed: () => setState(() => _selectedTab = 3),
            tooltip: 'Open profile',
            style: IconButton.styleFrom(
              backgroundColor: scheme.surface,
              foregroundColor: scheme.onSurface,
              fixedSize: const Size(48, 48),
            ),
            icon: const Icon(Icons.person_outline_rounded),
          ),
        ),
      ],
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Widget _balanceCard({bool walletActions = false}) {
    return BalanceCard(
      balanceVisible: _balanceVisible,
      onVisibilityChanged: (visible) =>
          setState(() => _balanceVisible = visible),
      addMoneyLabel: walletActions ? 'Fund' : 'Add money',
      sendMoneyLabel: walletActions ? 'Withdraw' : 'Send money',
      onAddMoney: () => _openService(
        const _Service(
          name: 'Add money',
          icon: Icons.add_rounded,
          color: _green,
          targetLabel: '',
          targetHint: '',
          requiresNetwork: false,
          requiresTarget: false,
        ),
      ),
      onSendMoney: () => _openService(
        walletActions
            ? const _Service(
                name: 'Withdraw money',
                icon: Icons.arrow_upward_rounded,
                color: _accent,
                targetLabel: '',
                targetHint: '',
                requiresNetwork: false,
                requiresTarget: false,
              )
            : _HskDataShellState._services[4],
      ),
    );
  }

  Widget _quickActions() {
    final actions = [
      (
        label: 'Airtime',
        icon: Icons.phone_android_rounded,
        service: _HskDataShellState._services[0],
      ),
      (
        label: 'Data',
        icon: Icons.wifi_rounded,
        service: _HskDataShellState._services[1],
      ),
      (
        label: 'Transfer',
        icon: Icons.swap_horiz_rounded,
        service: _HskDataShellState._services[4],
      ),
    ];
    return Row(
      children: [
        for (var index = 0; index < actions.length; index++) ...[
          if (index > 0) const SizedBox(width: AppSpacing.x2),
          Expanded(
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.medium),
              child: EffectButton(
                color: actions[index].service.color,
                glowIntensity: 0.28,
                shineMode: ShineTriggerMode.onPress,
                glowMode: GlowMode.onPress,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  onTap: actions[index].label == 'Data'
                      ? _openDataPlans
                      : () => _openService(actions[index].service),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.x3,
                      horizontal: AppSpacing.x2,
                    ),
                    child: Column(
                      children: [
                        GlowEffect(
                          color: actions[index].service.color,
                          intensity: 0.32,
                          mode: GlowMode.selected,
                          radius: BorderRadius.circular(AppRadius.pill),
                          child: Icon(
                            actions[index].icon,
                            color: actions[index].service.color,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          actions[index].label,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _serviceGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 350 ? 2 : 3;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _HskDataShellState._services.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: AppSpacing.x2,
            crossAxisSpacing: AppSpacing.x2,
            childAspectRatio: columns == 2 ? 1.25 : 1.04,
          ),
          itemBuilder: (context, index) {
            final service = _HskDataShellState._services[index];
            return AnimatedEntry(
              delay: Duration(milliseconds: 45 * index),
              child: Hero(
                tag: 'service-${service.name}',
                child: ServiceTile(
                  name: service.name,
                  icon: service.icon,
                  color: service.color,
                  onTap: service.name == 'Data'
                      ? _openDataPlans
                      : () => _openService(service),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _promotionBanner(ColorScheme scheme) {
    return AppCard(
      color: scheme.secondaryContainer,
      padding: const EdgeInsets.all(AppSpacing.x4),
      child: Row(
        children: [
          Container(
            width: AppSize.touchTarget,
            height: AppSize.touchTarget,
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.small),
            ),
            child: Icon(Icons.shield_rounded, color: scheme.secondary),
          ),
          const SizedBox(width: AppSpacing.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'A safer way to stay connected',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.x1),
                Text(
                  'Payments remain off until trusted providers are connected.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _demoFootnote() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.shield_outlined,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          size: AppSize.smallIcon,
        ),
        const SizedBox(width: AppSpacing.x1),
        Text(
          'Sample data · Payments are not connected yet',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
