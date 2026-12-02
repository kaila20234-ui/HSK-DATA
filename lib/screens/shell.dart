part of '../main.dart';

class HskDataShell extends StatefulWidget {
  const HskDataShell({
    super.key,
    this.phoneNumber,
    this.accountNumber,
    this.isPreview = false,
    this.profileController,
    this.walletController,
    this.purchaseRepository,
    this.walletFundingRepository,
    this.profilePhotoController,
  });

  final String? phoneNumber;
  final String? accountNumber;
  final bool isPreview;
  final ProfileController? profileController;
  final WalletController? walletController;
  final PurchaseRepository? purchaseRepository;
  final WalletFundingRepository? walletFundingRepository;
  final ProfilePhotoController? profilePhotoController;

  @override
  State<HskDataShell> createState() => _HskDataShellState();
}

class _HskDataShellState extends State<HskDataShell>
    with _HomeScreen, _ActivityScreen, _WalletScreen, _ProfileScreen {
  @override
  late final ProfileController _profileController;
  late final bool _ownsProfileController;
  @override
  late final WalletController _walletController;
  late final bool _ownsWalletController;
  @override
  late final PurchaseRepository _purchaseRepository;
  @override
  late final WalletFundingRepository _walletFundingRepository;
  @override
  late final ProfilePhotoController _profilePhotoController;
  late final bool _ownsProfilePhotoController;

  @override
  int _selectedTab = 0;

  @override
  bool _balanceVisible = false;

  @override
  void initState() {
    super.initState();
    _ownsProfileController = widget.profileController == null;
    _profileController =
        widget.profileController ??
        ProfileController(
          repository: widget.isPreview
              ? InMemoryProfileRepository()
              : FirebaseProfileRepository(),
        );
    _profileController.addListener(_handleProfileChanged);
    if (!_profileController.hasLoaded) {
      unawaited(_profileController.load());
    }
    _ownsProfilePhotoController = widget.profilePhotoController == null;
    _profilePhotoController =
        widget.profilePhotoController ??
        ProfilePhotoController(
          repository: widget.isPreview
              ? const LocalProfilePhotoRepository()
              : Firebase.apps.isEmpty
              ? InMemoryProfilePhotoRepository()
              : FirebaseProfilePhotoRepository(),
        );
    _profilePhotoController.addListener(_handleProfileChanged);
    unawaited(_loadProfilePhoto());
    _ownsWalletController = widget.walletController == null;
    _walletController =
        widget.walletController ??
        WalletController(
          walletRepository: FirebaseWalletRepository(),
          transactionRepository: FirebaseTransactionRepository(),
        );
    _walletController.addListener(_handleWalletChanged);
    _purchaseRepository =
        widget.purchaseRepository ?? FirebasePurchaseRepository();
    _walletFundingRepository =
        widget.walletFundingRepository ?? FirebaseWalletFundingRepository();
    if (!widget.isPreview) {
      unawaited(_walletController.load());
    }
    SettingsStore.hideBalanceNotifier.addListener(
      _handleHideBalancePreferenceChanged,
    );
    _loadHideBalancePreference();
  }

  void _handleProfileChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadProfilePhoto() async {
    try {
      await _profilePhotoController.load();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'profile photo',
          context: ErrorDescription('while loading the profile photo'),
        ),
      );
    }
  }

  void _handleWalletChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadHideBalancePreference() async {
    try {
      final hideByDefault = await SettingsStore(
        inMemory: widget.isPreview,
      ).readHideBalanceByDefault();
      if (mounted) SettingsStore.hideBalanceNotifier.value = hideByDefault;
    } on PlatformException catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'settings',
          context: ErrorDescription(
            'while loading the balance visibility setting',
          ),
        ),
      );
    } on MissingPluginException catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'settings',
          context: ErrorDescription(
            'while loading the balance visibility setting',
          ),
        ),
      );
    }
  }

  void _handleHideBalancePreferenceChanged() {
    if (!mounted) return;
    setState(() => _balanceVisible = !SettingsStore.hideBalanceNotifier.value);
  }

  @override
  void dispose() {
    _profileController.removeListener(_handleProfileChanged);
    _profileController.clear();
    if (_ownsProfileController) _profileController.dispose();
    _profilePhotoController.removeListener(_handleProfileChanged);
    if (_ownsProfilePhotoController) _profilePhotoController.dispose();
    _walletController.removeListener(_handleWalletChanged);
    _walletController.clear();
    if (_ownsWalletController) _walletController.dispose();
    SettingsStore.hideBalanceNotifier.removeListener(
      _handleHideBalancePreferenceChanged,
    );
    super.dispose();
  }

  static const _services = <_Service>[
    _Service(
      name: 'Airtime',
      icon: Icons.phone_android_rounded,
      color: _serviceAirtime,
      targetLabel: 'Phone number',
      targetHint: 'e.g. 080 1234 5678',
    ),
    _Service(
      name: 'Data',
      icon: Icons.wifi_rounded,
      color: _serviceData,
      targetLabel: 'Phone number',
      targetHint: 'e.g. 080 1234 5678',
    ),
    _Service(
      name: 'Electricity',
      icon: Icons.bolt_rounded,
      color: _serviceElectricity,
      targetLabel: 'Meter number',
      targetHint: 'Enter your meter number',
      requiresNetwork: false,
      formType: _ServiceFormType.electricity,
    ),
    _Service(
      name: 'TV',
      icon: Icons.live_tv_rounded,
      color: _serviceTelevision,
      targetLabel: 'Smartcard number',
      targetHint: 'Enter your smartcard number',
      requiresNetwork: false,
      formType: _ServiceFormType.television,
    ),
    _Service(
      name: 'Transfer',
      icon: Icons.swap_horiz_rounded,
      color: _serviceTransfer,
      targetLabel: 'Account number',
      targetHint: '10-digit HSK-DATA number or +234 phone',
      requiresNetwork: false,
      formType: _ServiceFormType.transfer,
    ),
    _Service(
      name: 'Airtime to cash',
      icon: Icons.currency_exchange_rounded,
      color: _serviceAirtimeCash,
      targetLabel: 'Phone number',
      targetHint: 'Enter the airtime phone number',
      requiresNetwork: false,
      formType: _ServiceFormType.comingSoon,
    ),
  ];

  static const _transactions = <TransactionItem>[
    TransactionItem(
      title: 'MTN Data',
      subtitle: 'Today · 10:42 AM',
      amount: '− ₦2,000',
      icon: Icons.wifi_rounded,
      color: _serviceData,
      status: 'Successful',
    ),
    TransactionItem(
      title: 'Airtime',
      subtitle: 'Yesterday · 6:18 PM',
      amount: '− ₦1,000',
      icon: Icons.phone_android_rounded,
      color: _serviceAirtime,
      status: 'Successful',
    ),
    TransactionItem(
      title: 'Wallet funding',
      subtitle: '12 Oct · 9:05 AM',
      amount: '+ ₦10,000',
      icon: Icons.account_balance_wallet_rounded,
      color: _serviceTransfer,
      status: 'Successful',
      incoming: true,
    ),
  ];

  @override
  void _openService(_Service service, {_DataPlan? initialPlan}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ShineEffectScope(
        slots: 2,
        child: _ServiceSheet(
          service: service,
          initialPlan: initialPlan,
          catalogItems: _walletController.catalog,
          isPreview: widget.isPreview,
          purchaseRepository: _purchaseRepository,
          onReview: (details) {
            _showReviewSummary(service, details);
          },
        ),
      ),
    );
  }

  @override
  Future<void> _openDataPlans() async {
    final selectedPlan = await Navigator.of(context).push<_DataPlan>(
      MaterialPageRoute<_DataPlan>(
        builder: (_) => _DataPlansScreen(
          walletController: _walletController,
          isPreview: widget.isPreview,
        ),
      ),
    );
    if (!mounted || selectedPlan == null) return;
    _openService(_services[1], initialPlan: selectedPlan);
  }

  void _showDemoNotice(_Service service, Map<String, String> details) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            Icons.receipt_long_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        title: const Text('Payment preview'),
        content: Text(
          '${service.name}\n'
          '${details.entries.map((entry) => '${entry.key}: ${entry.key == 'Amount' ? '₦' : ''}${entry.value}').join('\n')}\n\n'
          'This is a demo preview. No payment provider is connected, '
          'so no money will be moved.',
        ),
        actions: [
          EffectButton(
            shineMode: ShineTriggerMode.onPress,
            color: Theme.of(context).colorScheme.primary,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Got it'),
            ),
          ),
        ],
      ),
    );
  }

  void _showReviewSummary(_Service service, Map<String, String> details) {
    if (!widget.isPreview) {
      final structuredDetails = <String, Object?>{
        for (final entry in details.entries)
          if (entry.key != 'Amount')
            _callableDetailsField(entry.key): entry.value,
      };
      final amountKobo = _nairaTextToKobo(details['Amount']);
      if (service.formType == _ServiceFormType.transfer && amountKobo != null) {
        structuredDetails['amountKobo'] = amountKobo;
      }
      final attempt = PurchaseAttempt(
        service: _serviceCode(service),
        details: structuredDetails,
        displayAmountKobo: amountKobo,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PurchaseFlowScreen(
            attempt: attempt,
            repository: _purchaseRepository,
            pinRepository: const SecurePinRepository(),
            isTransfer: service.formType == _ServiceFormType.transfer,
            onCompleted: _walletController.refreshAfterMutation,
          ),
        ),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return ShineEffectScope(
          slots: 2,
          child: SafeArea(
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
                    'Review ${service.name.toLowerCase()}',
                    style: Theme.of(sheetContext).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: AppSpacing.x2),
                  Text(
                    'Check the details before viewing the preview.',
                    style: Theme.of(sheetContext).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  AppCard(
                    color: scheme.surfaceContainerHighest,
                    child: Column(
                      children: [
                        _summaryRow('Service', service.name),
                        for (final entry in details.entries)
                          _summaryRow(
                            entry.key,
                            entry.key == 'Amount'
                                ? '₦${entry.value}'
                                : entry.value,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  Text(
                    'Preview only. No payment will be made.',
                    style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  SizedBox(
                    width: double.infinity,
                    child: EffectButton(
                      color: scheme.primary,
                      glowIntensity: 0.45,
                      shineMode: ShineTriggerMode.idle,
                      staggerIndex: 1,
                      child: FilledButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _showDemoNotice(service, details);
                        },
                        child: const Text('Continue to preview'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _serviceCode(_Service service) => switch (service.formType) {
    _ServiceFormType.transfer => 'transfer',
    _ServiceFormType.electricity => 'electricity',
    _ServiceFormType.television => 'tv',
    _ServiceFormType.comingSoon => 'airtime_to_cash',
    _ServiceFormType.standard => service.name.toLowerCase(),
  };

  String _callableDetailsField(String label) => switch (label) {
    'Network' => 'network',
    'Phone number' => 'phone',
    'Meter number' => 'meterNumber',
    'Meter type' => 'meterType',
    'Disco / provider' || 'TV provider' => 'provider',
    'Smartcard number' => 'smartcardNumber',
    'Plan' => 'planName',
    'Account number' => 'recipientAccountNumber',
    'Account name' => 'recipientMaskedName',
    'Recipient type' => 'recipientType',
    'Note' => 'note',
    _ => label,
  };

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.x2),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = _appL10n(context);
    final pages = <Widget>[
      _homePage(),
      _activityPage(),
      _walletPage(),
      _profilePage(),
    ];

    return ShineEffectScope(
      slots: 2,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: AnimatedSwitcher(
            duration: AppMotion.duration(
              context,
              const Duration(milliseconds: 280),
            ),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.025, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(_selectedTab),
              child:
                  _selectedTab == 0 &&
                      !widget.isPreview &&
                      !_profileController.hasLoaded
                  ? _profileLoadPage()
                  : pages[_selectedTab],
            ),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedTab,
          onDestinationSelected: (index) =>
              setState(() => _selectedTab = index),
          destinations: [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: _tabIcon(Icons.home_rounded, 0),
              label: l10n.homeTab,
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: _tabIcon(Icons.receipt_long_rounded, 1),
              label: l10n.activityTab,
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: _tabIcon(Icons.account_balance_wallet_rounded, 2),
              label: l10n.walletTab,
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: _tabIcon(Icons.person_rounded, 3),
              label: l10n.profileTab,
            ),
          ],
        ),
      ),
    );
  }

  Widget _profileLoadPage() {
    final error = _profileController.loadError;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x6),
          child: error == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _profileSkeletonLine(width: 150, height: 24),
                    const SizedBox(height: AppSpacing.x2),
                    _profileSkeletonLine(width: 220, height: 32),
                    const SizedBox(height: AppSpacing.x6),
                    _profileSkeletonLine(width: double.infinity, height: 150),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 40),
                    const SizedBox(height: AppSpacing.x3),
                    Text(
                      'Could not load your profile: $error',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.x3),
                    OutlinedButton.icon(
                      onPressed: _profileController.load,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _profileSkeletonLine({required double width, required double height}) {
    return RepaintBoundary(
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppRadius.medium),
          ),
        ),
      ),
    );
  }

  Widget _tabIcon(IconData icon, int index) {
    return RepaintBoundary(
      child: GlowEffect(
        color: Theme.of(context).colorScheme.primary,
        intensity: 0.3,
        mode: GlowMode.pulsing,
        enabled: _selectedTab == index,
        radius: BorderRadius.circular(AppRadius.pill),
        child: ShineEffect(
          triggerMode: ShineTriggerMode.onPress,
          sweepOnPress: false,
          startOnMount: true,
          enabled: _selectedTab == index,
          triggerKey: _selectedTab == index ? index : null,
          radius: BorderRadius.circular(AppRadius.pill),
          key: ValueKey('selected-tab-$index'),
          child: AnimatedScale(
            scale: _selectedTab == index ? 1.12 : 1,
            duration: AppMotion.duration(
              context,
              const Duration(milliseconds: 180),
            ),
            curve: Curves.easeOutCubic,
            child: Icon(icon),
          ),
        ),
      ),
    );
  }
}
