part of '../main.dart';

enum _ServiceFormType {
  standard,
  transfer,
  electricity,
  television,
  comingSoon,
}

int? _nairaTextToKobo(String? value) {
  final normalized = (value ?? '').replaceAll(',', '').trim();
  if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(normalized)) return null;
  final parts = normalized.split('.');
  final naira = int.tryParse(parts.first);
  if (naira == null) return null;
  final fraction = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
  final amountKobo = naira * 100 + fraction;
  return amountKobo <= 9007199254740991 ? amountKobo : null;
}

const _minimumAirtimeAmountKobo = 10000;
const _maximumAirtimeAmountKobo = 10000000;

class _Service {
  const _Service({
    required this.name,
    required this.icon,
    required this.color,
    required this.targetLabel,
    required this.targetHint,
    this.requiresNetwork = true,
    this.requiresTarget = true,
    this.formType = _ServiceFormType.standard,
  });

  final String name;
  final IconData icon;
  final Color color;
  final String targetLabel;
  final String targetHint;
  final bool requiresNetwork;
  final bool requiresTarget;
  final _ServiceFormType formType;
}

class _DataPlan {
  const _DataPlan({
    required this.network,
    required this.name,
    required this.validity,
    required this.price,
    this.planCode,
    this.catalogItemId,
    int? priceKobo,
  }) : priceKobo = priceKobo ?? price * 100;

  final String network;
  final String name;
  final String validity;
  final int price;
  final String? planCode;
  final String? catalogItemId;
  final int priceKobo;

  factory _DataPlan.fromCatalog(CatalogItem item) {
    final network = item.network ?? '';
    final prefix = network.isEmpty ? '' : '${network.toUpperCase()} ';
    final name = item.name.startsWith(prefix)
        ? item.name.substring(prefix.length)
        : item.name;
    return _DataPlan(
      network: network.toUpperCase(),
      name: name,
      validity: item.validity,
      price: item.priceKobo ~/ 100,
      planCode: item.planCode,
      catalogItemId: item.id,
      priceKobo: item.priceKobo,
    );
  }
}

const _sampleDataPlans = <String, List<_DataPlan>>{
  'MTN': [
    _DataPlan(network: 'MTN', name: '1 GB', validity: '1 day', price: 500),
    _DataPlan(network: 'MTN', name: '2 GB', validity: '2 days', price: 750),
    _DataPlan(network: 'MTN', name: '3 GB', validity: '7 days', price: 1500),
    _DataPlan(network: 'MTN', name: '5 GB', validity: '30 days', price: 3500),
  ],
  'Airtel': [
    _DataPlan(network: 'Airtel', name: '1 GB', validity: '1 day', price: 500),
    _DataPlan(network: 'Airtel', name: '2 GB', validity: '2 days', price: 750),
    _DataPlan(network: 'Airtel', name: '3 GB', validity: '7 days', price: 1500),
    _DataPlan(
      network: 'Airtel',
      name: '5 GB',
      validity: '30 days',
      price: 3500,
    ),
  ],
  'Glo': [
    _DataPlan(network: 'Glo', name: '1 GB', validity: '1 day', price: 500),
    _DataPlan(network: 'Glo', name: '2 GB', validity: '2 days', price: 750),
    _DataPlan(network: 'Glo', name: '3 GB', validity: '7 days', price: 1500),
    _DataPlan(network: 'Glo', name: '5 GB', validity: '30 days', price: 3500),
  ],
  '9mobile': [
    _DataPlan(network: '9mobile', name: '1 GB', validity: '1 day', price: 500),
    _DataPlan(network: '9mobile', name: '2 GB', validity: '2 days', price: 750),
    _DataPlan(
      network: '9mobile',
      name: '3 GB',
      validity: '7 days',
      price: 1500,
    ),
    _DataPlan(
      network: '9mobile',
      name: '5 GB',
      validity: '30 days',
      price: 3500,
    ),
  ],
};

class _DataPlansScreen extends StatefulWidget {
  const _DataPlansScreen({
    required this.walletController,
    required this.isPreview,
  });

  final WalletController walletController;
  final bool isPreview;

  @override
  State<_DataPlansScreen> createState() => _DataPlansScreenState();
}

class _DataPlansScreenState extends State<_DataPlansScreen> {
  String? _network;
  _DataPlan? _selectedPlan;

  @override
  Widget build(BuildContext context) {
    final livePlans = widget.walletController.catalog
        .where((item) => item.service == 'data' && item.active)
        .map(_DataPlan.fromCatalog)
        .toList();
    final plansByNetwork = widget.isPreview
        ? _sampleDataPlans
        : <String, List<_DataPlan>>{
            for (final plan in livePlans)
              plan.network: [
                ...livePlans.where((item) => item.network == plan.network),
              ],
          };
    final networks = plansByNetwork.keys.toList()..sort();
    final selectedNetwork = networks.contains(_network)
        ? _network!
        : networks.isEmpty
        ? null
        : networks.first;
    final plans = selectedNetwork == null
        ? const <_DataPlan>[]
        : plansByNetwork[selectedNetwork]!;
    final scheme = Theme.of(context).colorScheme;
    return ShineEffectScope(
      slots: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Buy data'),
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.x4,
              AppSpacing.x2,
              AppSpacing.x4,
              AppSpacing.x4,
            ),
            children: [
              Text(
                'Choose a data bundle',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.x1),
              const Text('Choose an available network plan.'),
              if (!widget.isPreview && widget.walletController.catalogLoading)
                const WalletDataShimmer(itemCount: 4)
              else if (!widget.isPreview &&
                  widget.walletController.catalogError != null)
                WalletDataError(
                  message: 'Could not load plans and prices.',
                  onRetry: widget.walletController.refreshCatalog,
                )
              else if (networks.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.x4),
                  child: Text('No active plans are available right now.'),
                )
              else ...[
                const SizedBox(height: AppSpacing.x4),
                const Text(
                  'Network',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppSpacing.x2),
                Wrap(
                  spacing: AppSpacing.x2,
                  children: networks.map((network) {
                    final selected = selectedNetwork == network;
                    return GlowEffect(
                      color: scheme.primary,
                      intensity: 0.28,
                      mode: selected ? GlowMode.selected : GlowMode.onPress,
                      radius: BorderRadius.circular(AppRadius.pill),
                      child: ShineEffect(
                        triggerMode: ShineTriggerMode.onPress,
                        sweepOnPress: false,
                        triggerKey: selected ? network : null,
                        radius: BorderRadius.circular(AppRadius.pill),
                        child: ChoiceChip(
                          avatar: Icon(
                            Icons.cell_tower_rounded,
                            size: AppSize.smallIcon,
                            color: selected
                                ? scheme.onPrimaryContainer
                                : scheme.primary,
                          ),
                          label: Text(network),
                          selected: selected,
                          onSelected: (_) {
                            setState(() {
                              _network = network;
                              _selectedPlan = null;
                            });
                          },
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.x3),
                ...plans.asMap().entries.map(
                  (entry) => AnimatedEntry(
                    delay: Duration(milliseconds: 45 * entry.key),
                    child: _planCard(entry.value),
                  ),
                ),
                const SizedBox(height: AppSpacing.x2),
                if (widget.isPreview)
                  AppCard(
                    color: scheme.tertiaryContainer,
                    padding: const EdgeInsets.all(AppSpacing.x3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          color: scheme.onTertiaryContainer,
                          size: AppSize.smallIcon,
                        ),
                        const SizedBox(width: AppSpacing.x2),
                        Expanded(
                          child: Text(
                            'Sample plans and prices for the app preview. '
                            'No payment will be made.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onTertiaryContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.x4,
              AppSpacing.x1,
              AppSpacing.x4,
              AppSpacing.x3,
            ),
            child: EffectButton(
              enabled: _selectedPlan != null,
              color: scheme.primary,
              glowIntensity: 0.45,
              shineMode: ShineTriggerMode.idle,
              child: SizedBox(
                child: FilledButton(
                  onPressed: _selectedPlan == null
                      ? null
                      : () => Navigator.pop(context, _selectedPlan),
                  child: Text(
                    _selectedPlan == null
                        ? 'Select a bundle'
                        : 'Continue · ${formatKoboAsNaira(_selectedPlan!.priceKobo)}',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _planCard(_DataPlan plan) {
    final isSelected = _selectedPlan?.catalogItemId != null
        ? _selectedPlan?.catalogItemId == plan.catalogItemId
        : identical(_selectedPlan, plan);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isSelected
            ? Theme.of(context).colorScheme.primaryContainer
            : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: GlowEffect(
          color: Theme.of(context).colorScheme.primary,
          intensity: 0.32,
          mode: isSelected ? GlowMode.selected : GlowMode.onPress,
          radius: BorderRadius.circular(AppRadius.medium),
          child: ShineEffect(
            triggerMode: ShineTriggerMode.onPress,
            sweepOnPress: false,
            triggerKey: isSelected ? plan.name : null,
            radius: BorderRadius.circular(AppRadius.medium),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              onTap: () => setState(() => _selectedPlan = plan),
              child: AnimatedContainer(
                duration: AppMotion.duration(
                  context,
                  const Duration(milliseconds: 180),
                ),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  border: Border.all(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outlineVariant,
                    width: isSelected ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: AppSize.servicePlanIcon,
                      height: AppSize.servicePlanIcon,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: Icon(
                        Icons.wifi_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.x3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            plan.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.x1),
                          Text(
                            'Valid for ${plan.validity}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatKoboAsNaira(plan.priceKobo),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(width: AppSpacing.x1),
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                      size: AppSize.mediumIcon,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ServiceSheet extends StatefulWidget {
  const _ServiceSheet({
    required this.service,
    required this.onReview,
    required this.catalogItems,
    required this.isPreview,
    required this.purchaseRepository,
    this.initialPlan,
  });

  final _Service service;
  final _DataPlan? initialPlan;
  final List<CatalogItem> catalogItems;
  final bool isPreview;
  final PurchaseRepository purchaseRepository;
  final void Function(Map<String, String> details) onReview;

  @override
  State<_ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends State<_ServiceSheet> {
  final _formKey = GlobalKey<FormState>();
  final _targetController = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  late String _network;
  String _recipientType = 'HSK-DATA account';
  String _meterType = 'Prepaid';
  String _provider = 'Choose provider';
  String _televisionPlan = 'Choose plan';
  _DataPlan? _selectedPlan;
  CatalogItem? _selectedBillPlan;
  String? _recipientName;
  bool _lookingUpRecipient = false;
  String? _recipientLookupError;

  @override
  void initState() {
    super.initState();
    _selectedPlan = widget.initialPlan;
    final networks = _availableNetworks;
    _network =
        widget.initialPlan?.network ??
        (networks.isEmpty ? 'MTN' : networks.first);
    if (_selectedPlan != null) {
      _amountController.text = (_selectedPlan!.priceKobo ~/ 100).toString();
    }
  }

  List<String> get _availableNetworks {
    if (widget.isPreview) return const ['MTN', 'Airtel', 'Glo', '9mobile'];
    return widget.catalogItems
        .where((item) => item.service == 'airtime' && item.active)
        .map((item) => item.network?.toUpperCase() ?? '')
        .where((network) => network.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  List<CatalogItem> get _airtimeItems => widget.catalogItems
      .where(
        (item) =>
            item.service == 'airtime' &&
            item.active &&
            item.network?.toLowerCase() == _network.toLowerCase(),
      )
      .toList();

  List<CatalogItem> get _billPlanItems => widget.catalogItems
      .where(
        (item) =>
            item.service == widget.service.name.toLowerCase() && item.active,
      )
      .toList();

  bool get _requiresCatalogSelection =>
      !widget.isPreview &&
      const {'Data', 'Electricity', 'TV'}.contains(widget.service.name);

  bool get _usesCatalogPrice =>
      widget.service.name == 'Data' ||
      (!widget.isPreview &&
          const {'Electricity', 'TV'}.contains(widget.service.name));

  CatalogItem? get _selectedCatalogItem {
    if (widget.service.name == 'Data') {
      final itemId = _selectedPlan?.catalogItemId;
      if (itemId == null) return null;
      for (final item in widget.catalogItems) {
        if (item.id == itemId) return item;
      }
      return null;
    }
    return _selectedBillPlan;
  }

  List<String> _providerOptions(String service) {
    if (widget.isPreview) {
      return service == 'electricity'
          ? const [
              'Choose provider',
              'IKEDC',
              'EKEDC',
              'AEDC',
              'IBEDC',
              'KEDCO',
              'Other',
            ]
          : const ['Choose provider', 'DStv', 'GOtv', 'StarTimes'];
    }
    final providers =
        widget.catalogItems
            .where((item) => item.service == service && item.active)
            .map((item) => item.network ?? '')
            .where((network) => network.isNotEmpty)
            .toSet()
            .map((network) => network.toUpperCase())
            .toList()
          ..sort();
    return ['Choose provider', ...providers];
  }

  List<String> get _tvPlanOptions {
    if (widget.isPreview) {
      return const ['Choose plan', 'Access', 'Family', 'Compact', 'Premium'];
    }
    return [
      'Choose plan',
      ...widget.catalogItems
          .where((item) => item.service == 'tv' && item.active)
          .where(
            (item) =>
                _provider == 'Choose provider' ||
                item.network?.toLowerCase() == _provider.toLowerCase(),
          )
          .map((item) => item.name),
    ];
  }

  CatalogItem? _billPlanForProvider(String provider) {
    if (provider == 'Choose provider' || widget.isPreview) return null;
    for (final item in _billPlanItems) {
      if (item.network?.toLowerCase() == provider.toLowerCase()) return item;
    }
    return null;
  }

  CatalogItem? _tvPlanByName(String name) {
    for (final item in widget.catalogItems) {
      if (item.service == 'tv' &&
          item.active &&
          item.name == name &&
          (widget.isPreview ||
              item.network?.toLowerCase() == _provider.toLowerCase())) {
        return item;
      }
    }
    return null;
  }

  void _setCatalogAmount(CatalogItem? item) {
    if (item == null) return;
    _amountController.text = _koboInputValue(item.priceKobo);
  }

  String _koboInputValue(int amountKobo) {
    final naira = amountKobo ~/ 100;
    final fraction = amountKobo % 100;
    return fraction == 0
        ? '$naira'
        : '$naira.${fraction.toString().padLeft(2, '0')}';
  }

  Future<void> _lookupRecipient() async {
    if (_validateAccountNumber(_targetController.text) != null) {
      setState(() {
        _recipientLookupError = 'Enter a valid 10-digit account number first.';
      });
      return;
    }
    setState(() {
      _lookingUpRecipient = true;
      _recipientLookupError = null;
      _recipientName = null;
    });
    try {
      final recipient = await widget.purchaseRepository.lookupRecipient(
        _targetController.text.trim(),
      );
      if (mounted) setState(() => _recipientName = recipient.maskedName);
    } catch (error) {
      if (mounted) {
        setState(
          () => _recipientLookupError = 'Could not look up recipient: $error',
        );
      }
    } finally {
      if (mounted) setState(() => _lookingUpRecipient = false);
    }
  }

  @override
  void dispose() {
    _targetController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.large),
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x6,
            AppSpacing.x3,
            AppSpacing.x6,
            AppSpacing.x6,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: AppSize.cardHandleWidth,
                    height: AppSize.cardHandleHeight,
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.x4),
                Row(
                  children: [
                    Hero(
                      tag: 'service-${widget.service.name}',
                      child: Container(
                        width: AppSize.touchTarget,
                        height: AppSize.touchTarget,
                        decoration: BoxDecoration(
                          color: widget.service.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.small),
                        ),
                        child: Icon(
                          widget.service.icon,
                          color: widget.service.color,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.x3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.service.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: AppSpacing.x1),
                          Text(
                            'A few details and you’re ready to review.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.x6),
                if (widget.service.name == 'Data' && _selectedPlan != null) ...[
                  _selectedPlanSummary(_selectedPlan!),
                  const SizedBox(height: AppSpacing.x4),
                ] else if (widget.service.requiresNetwork) ...[
                  Text(
                    'Network',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.x2),
                  _networkSelector(),
                  const SizedBox(height: AppSpacing.x4),
                  if (widget.service.name == 'Airtime') ...[
                    _amountQuickPicks(),
                    const SizedBox(height: AppSpacing.x4),
                  ],
                ],
                if (widget.service.formType == _ServiceFormType.comingSoon) ...[
                  AppCard(
                    color: scheme.secondaryContainer,
                    child: Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          color: scheme.onSecondaryContainer,
                        ),
                        const SizedBox(width: AppSpacing.x2),
                        const Expanded(
                          child: Text(
                            'Airtime to cash is coming soon. No network '
                            'selection or transaction is available yet.',
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (widget.service.formType ==
                    _ServiceFormType.transfer) ...[
                  _dropdownField(
                    label: 'Recipient type',
                    value: _recipientType,
                    options: const ['HSK-DATA account', 'Bank'],
                    onChanged: (value) => setState(() {
                      _recipientType = value;
                      _targetController.clear();
                      _recipientName = null;
                      _recipientLookupError = null;
                    }),
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  TextFormField(
                    controller: _targetController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: _recipientType == 'Bank'
                          ? 'Bank account number'
                          : 'HSK-DATA account number',
                      hintText: _recipientType == 'Bank'
                          ? 'Enter 10-digit bank account number'
                          : 'Enter 10-digit account number',
                      prefixIcon: const Icon(Icons.account_box_outlined),
                    ),
                    validator: _validateAccountNumber,
                  ),
                  const SizedBox(height: AppSpacing.x2),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Account name',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    child: Text(
                      _recipientType == 'Bank'
                          ? 'Bank transfer is coming soon'
                          : _recipientName ?? 'Name preview will appear here',
                    ),
                  ),
                  if (_recipientType == 'HSK-DATA account' &&
                      !widget.isPreview) ...[
                    const SizedBox(height: AppSpacing.x2),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _lookingUpRecipient
                            ? null
                            : _lookupRecipient,
                        icon: _lookingUpRecipient
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.search_rounded),
                        label: const Text('Look up recipient'),
                      ),
                    ),
                    if (_recipientLookupError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.x1),
                        child: Text(
                          _recipientLookupError!,
                          style: TextStyle(color: scheme.error),
                        ),
                      ),
                  ],
                  const SizedBox(height: AppSpacing.x3),
                  TextFormField(
                    controller: _noteController,
                    textInputAction: TextInputAction.next,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
                      prefixIcon: Icon(Icons.note_alt_outlined),
                    ),
                  ),
                ] else if (widget.service.formType ==
                    _ServiceFormType.electricity) ...[
                  _dropdownField(
                    label: 'Disco / provider',
                    value: _provider,
                    options: _providerOptions('electricity'),
                    onChanged: (value) => setState(() {
                      _provider = value;
                      _selectedBillPlan = _billPlanForProvider(value);
                      _setCatalogAmount(_selectedBillPlan);
                    }),
                    validator: (value) => value == 'Choose provider'
                        ? 'Choose a provider.'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  TextFormField(
                    controller: _targetController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Meter number',
                      hintText: 'Enter your meter number',
                      prefixIcon: Icon(Icons.electric_meter_outlined),
                    ),
                    validator: _validateRequiredTarget,
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  _dropdownField(
                    label: 'Meter type',
                    value: _meterType,
                    options: const ['Prepaid', 'Postpaid'],
                    onChanged: (value) => setState(() => _meterType = value),
                  ),
                ] else if (widget.service.formType ==
                    _ServiceFormType.television) ...[
                  _dropdownField(
                    label: 'TV provider',
                    value: _provider,
                    options: _providerOptions('tv'),
                    onChanged: (value) => setState(() {
                      _provider = value;
                      _selectedBillPlan = null;
                      _televisionPlan = 'Choose plan';
                    }),
                    validator: (value) => value == 'Choose provider'
                        ? 'Choose a provider.'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  TextFormField(
                    controller: _targetController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Smartcard number',
                      hintText: 'Enter your smartcard number',
                      prefixIcon: Icon(Icons.credit_card_rounded),
                    ),
                    validator: _validateRequiredTarget,
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  _dropdownField(
                    label: 'Plan',
                    value: _televisionPlan,
                    options: _tvPlanOptions,
                    onChanged: (value) => setState(() {
                      _televisionPlan = value;
                      _selectedBillPlan = _tvPlanByName(value);
                      _setCatalogAmount(_selectedBillPlan);
                    }),
                    validator: (value) =>
                        value == 'Choose plan' ? 'Choose a plan.' : null,
                  ),
                ] else if (widget.service.requiresTarget) ...[
                  Text(
                    widget.service.targetLabel,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: AppSpacing.x2),
                  TextFormField(
                    controller: _targetController,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: widget.service.targetHint,
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    ),
                    validator: _validateRequiredTarget,
                  ),
                  const SizedBox(height: AppSpacing.x4),
                ],
                if (widget.service.formType != _ServiceFormType.comingSoon) ...[
                  Text('Amount', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: AppSpacing.x2),
                  TextFormField(
                    controller: _amountController,
                    readOnly: _usesCatalogPrice,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      hintText: '0.00',
                      prefixText: '₦  ',
                      helperText: widget.service.name == 'Airtime'
                          ? 'Airtime minimum: ₦100'
                          : null,
                    ),
                    onChanged: widget.service.name == 'Airtime'
                        ? (_) => setState(() {})
                        : null,
                    validator: (value) {
                      if (_requiresCatalogSelection &&
                          _selectedCatalogItem == null) {
                        return 'Choose an available option first.';
                      }
                      final amountKobo = _nairaTextToKobo(value);
                      if (amountKobo == null || amountKobo <= 0) {
                        return 'Enter an amount greater than ₦0.';
                      }
                      if (widget.service.name == 'Airtime' &&
                          amountKobo < _minimumAirtimeAmountKobo) {
                        return 'Airtime amount must be at least ₦100.';
                      }
                      if (widget.service.name == 'Airtime' &&
                          amountKobo > _maximumAirtimeAmountKobo) {
                        return 'Airtime amount cannot exceed ₦100,000.';
                      }
                      return null;
                    },
                  ),
                  if (!_requiresCatalogSelection &&
                      widget.service.name != 'Airtime') ...[
                    const SizedBox(height: AppSpacing.x3),
                    _amountQuickPicks(),
                  ],
                ],
                const SizedBox(height: AppSpacing.x3),
                AppCard(
                  color: scheme.secondaryContainer,
                  padding: const EdgeInsets.all(AppSpacing.x3),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: scheme.onSecondaryContainer,
                        size: AppSize.mediumIcon,
                      ),
                      const SizedBox(width: AppSpacing.x2),
                      Expanded(
                        child: Text(
                          widget.service.formType ==
                                      _ServiceFormType.comingSoon ||
                                  (widget.service.formType ==
                                          _ServiceFormType.transfer &&
                                      _recipientType == 'Bank')
                              ? 'Coming soon. No payment or transaction is available.'
                              : widget.isPreview
                              ? 'You’ll review a preview. No payment will be made.'
                              : 'Details and price will be verified by HSK-DATA before processing.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSecondaryContainer),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.x4),
                SizedBox(
                  width: double.infinity,
                  child: EffectButton(
                    color: scheme.primary,
                    glowIntensity: 0.45,
                    shineMode: ShineTriggerMode.idle,
                    child: FilledButton(
                      onPressed:
                          widget.service.formType ==
                                  _ServiceFormType.comingSoon ||
                              (widget.service.formType ==
                                      _ServiceFormType.transfer &&
                                  _recipientType == 'Bank')
                          ? null
                          : _review,
                      child: Text(
                        widget.service.formType ==
                                    _ServiceFormType.comingSoon ||
                                (widget.service.formType ==
                                        _ServiceFormType.transfer &&
                                    _recipientType == 'Bank')
                            ? 'Coming soon'
                            : 'Review details',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _networkSelector() {
    final networks = _availableNetworks;
    if (networks.isEmpty) {
      return Text(
        widget.isPreview
            ? 'No networks available.'
            : 'No active network plans are available.',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return Wrap(
      spacing: AppSpacing.x2,
      runSpacing: AppSpacing.x1,
      children: networks.map((network) {
        final selected = _network == network;
        return GlowEffect(
          color: Theme.of(context).colorScheme.primary,
          intensity: 0.28,
          mode: selected ? GlowMode.selected : GlowMode.onPress,
          radius: BorderRadius.circular(AppRadius.pill),
          child: ShineEffect(
            triggerMode: ShineTriggerMode.onPress,
            sweepOnPress: false,
            triggerKey: selected ? network : null,
            radius: BorderRadius.circular(AppRadius.pill),
            child: ChoiceChip(
              label: Text(network),
              selected: selected,
              showCheckmark: false,
              onSelected: (_) => setState(() {
                _network = network;
                _amountController.clear();
              }),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _dropdownField({
    required String label,
    required String value,
    required List<String> options,
    required ValueChanged<String> onChanged,
    FormFieldValidator<String>? validator,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: options
          .map((option) => DropdownMenuItem(value: option, child: Text(option)))
          .toList(),
      validator: validator,
      onChanged: (selection) {
        if (selection != null) onChanged(selection);
      },
    );
  }

  String? _validateRequiredTarget(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter ${widget.service.targetLabel.toLowerCase()}.';
    }
    if (widget.service.targetLabel == 'Phone number' &&
        !isValidPurchasePhone(value)) {
      return 'Enter a valid Nigerian phone number.';
    }
    if (value.trim().length < 5) {
      return 'Please check the details and try again.';
    }
    return null;
  }

  String? _validateAccountNumber(String? value) {
    final accountNumber = value?.trim() ?? '';
    if (!RegExp(r'^\d{10}$').hasMatch(accountNumber)) {
      return 'Enter a valid 10-digit account number.';
    }
    return null;
  }

  Widget _amountQuickPicks() {
    final airtimeOptions =
        widget.service.name == 'Airtime' && !widget.isPreview;
    final catalogItems = airtimeOptions ? _airtimeItems : const <CatalogItem>[];
    final amounts = airtimeOptions
        ? catalogItems.map((item) => item.priceKobo ~/ 100).toSet().toList()
        : const [100, 200, 500, 1000];
    final selectedAmount = _nairaTextToKobo(_amountController.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Quick amount', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: AppSpacing.x1),
        Wrap(
          spacing: AppSpacing.x2,
          children: amounts.map((amount) {
            final amountKobo = amount * 100;
            final selected = selectedAmount == amountKobo;
            return GlowEffect(
              color: Theme.of(context).colorScheme.primary,
              intensity: 0.28,
              mode: selected ? GlowMode.selected : GlowMode.onPress,
              radius: BorderRadius.circular(AppRadius.pill),
              child: ShineEffect(
                triggerMode: ShineTriggerMode.onPress,
                sweepOnPress: false,
                triggerKey: selected ? amount : null,
                radius: BorderRadius.circular(AppRadius.pill),
                child: ChoiceChip(
                  label: Text(formatKoboAsNaira(amountKobo)),
                  selected: selected,
                  onSelected: (_) {
                    setState(() {
                      _amountController.text = amount.toString();
                      _amountController.selection = TextSelection.collapsed(
                        offset: _amountController.text.length,
                      );
                    });
                  },
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  void _review() {
    if (widget.service.formType == _ServiceFormType.comingSoon) return;
    if (!_formKey.currentState!.validate()) return;
    if (widget.service.formType == _ServiceFormType.transfer &&
        _recipientType == 'Bank') {
      return;
    }
    if (widget.service.formType == _ServiceFormType.transfer &&
        !widget.isPreview &&
        _recipientName == null) {
      setState(
        () => _recipientLookupError =
            'Look up the recipient before confirming the transfer.',
      );
      return;
    }
    if (_requiresCatalogSelection && _selectedCatalogItem == null) {
      return;
    }
    final details = <String, String>{'Amount': _amountController.text.trim()};
    switch (widget.service.formType) {
      case _ServiceFormType.transfer:
        details['Recipient type'] = _recipientType;
        details['Account number'] = _targetController.text.trim();
        details['Account name'] = _recipientType == 'Bank'
            ? 'Bank transfer is coming soon'
            : _recipientName ?? 'Name preview will appear here';
        if (_noteController.text.trim().isNotEmpty) {
          details['Note'] = _noteController.text.trim();
        }
      case _ServiceFormType.electricity:
        details['Disco / provider'] = _provider;
        details['Meter number'] = _targetController.text.trim();
        details['Meter type'] = _meterType;
        if (_selectedBillPlan != null) {
          details['catalogItemId'] = _selectedBillPlan!.id;
          details['planCode'] = _selectedBillPlan!.planCode;
        }
      case _ServiceFormType.television:
        details['TV provider'] = _provider;
        details['Smartcard number'] = _targetController.text.trim();
        details['Plan'] = _televisionPlan;
        if (_selectedBillPlan != null) {
          details['catalogItemId'] = _selectedBillPlan!.id;
          details['planCode'] = _selectedBillPlan!.planCode;
        }
      case _ServiceFormType.standard:
        if (widget.service.requiresNetwork) {
          details['Network'] = _network;
        }
        if (_targetController.text.trim().isNotEmpty) {
          details[widget.service.targetLabel] = _targetController.text.trim();
        }
        if (_selectedPlan != null) {
          details['Plan'] = _selectedPlan!.name;
          if (_selectedPlan!.planCode != null) {
            details['planCode'] = _selectedPlan!.planCode!;
          }
          if (_selectedPlan!.catalogItemId != null) {
            details['catalogItemId'] = _selectedPlan!.catalogItemId!;
          }
        }
      case _ServiceFormType.comingSoon:
        return;
    }
    Navigator.pop(context);
    widget.onReview(details);
  }

  Widget _selectedPlanSummary(_DataPlan plan) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      color: scheme.primaryContainer,
      padding: const EdgeInsets.all(AppSpacing.x3),
      child: Row(
        children: [
          Icon(
            Icons.wifi_rounded,
            color: scheme.onPrimaryContainer,
            size: AppSize.mediumIcon,
          ),
          const SizedBox(width: AppSpacing.x2),
          Expanded(
            child: Text(
              '${plan.network} · ${plan.name}\nValid for ${plan.validity}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            formatKoboAsNaira(plan.priceKobo),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: scheme.onPrimaryContainer),
          ),
        ],
      ),
    );
  }
}
