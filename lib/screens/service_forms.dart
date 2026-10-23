part of '../main.dart';

enum _ServiceFormType {
  standard,
  transfer,
  electricity,
  television,
  comingSoon,
}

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
  });

  final String network;
  final String name;
  final String validity;
  final int price;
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
  const _DataPlansScreen();

  @override
  State<_DataPlansScreen> createState() => _DataPlansScreenState();
}

class _DataPlansScreenState extends State<_DataPlansScreen> {
  String _network = 'MTN';
  _DataPlan? _selectedPlan;

  @override
  Widget build(BuildContext context) {
    final plans = _sampleDataPlans[_network]!;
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
              const Text('Pick your network and the bundle that suits you.'),
              const SizedBox(height: AppSpacing.x4),
              const Text(
                'Network',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacing.x2),
              Wrap(
                spacing: AppSpacing.x2,
                children: _sampleDataPlans.keys.map((network) {
                  final selected = _network == network;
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
                        'Sample plans and prices for the app preview. Actual '
                        'bundles and prices must come from the connected provider.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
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
                        : 'Continue · ₦${_selectedPlan!.price}',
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
    final isSelected = _selectedPlan == plan;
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
                      '₦${plan.price}',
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
    this.initialPlan,
  });

  final _Service service;
  final _DataPlan? initialPlan;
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

  @override
  void initState() {
    super.initState();
    _selectedPlan = widget.initialPlan;
    _network = widget.initialPlan?.network ?? 'MTN';
    if (_selectedPlan != null) {
      _amountController.text = _selectedPlan!.price.toString();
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
                          : 'Name preview will appear here',
                    ),
                  ),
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
                    options: const [
                      'Choose provider',
                      'IKEDC',
                      'EKEDC',
                      'AEDC',
                      'IBEDC',
                      'KEDCO',
                      'Other',
                    ],
                    onChanged: (value) => setState(() => _provider = value),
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
                    options: const [
                      'Choose provider',
                      'DStv',
                      'GOtv',
                      'StarTimes',
                    ],
                    onChanged: (value) => setState(() => _provider = value),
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
                    options: const [
                      'Choose plan',
                      'Access',
                      'Family',
                      'Compact',
                      'Premium',
                    ],
                    onChanged: (value) =>
                        setState(() => _televisionPlan = value),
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
                    readOnly: widget.service.name == 'Data',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: '0.00',
                      prefixText: '₦  ',
                    ),
                    validator: (value) {
                      if (widget.service.name == 'Data' &&
                          _selectedPlan == null) {
                        return 'Choose a data bundle first.';
                      }
                      final amount = double.tryParse(
                        (value ?? '').replaceAll(',', '').trim(),
                      );
                      if (amount == null || amount <= 0) {
                        return 'Enter an amount greater than ₦0.';
                      }
                      return null;
                    },
                  ),
                  if (widget.service.name != 'Data') ...[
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
                          widget.service.formType == _ServiceFormType.comingSoon
                              ? 'Coming soon. No payment or transaction is available.'
                              : 'You’ll review a preview. No payment will be made.',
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
                          widget.service.formType == _ServiceFormType.comingSoon
                          ? null
                          : _review,
                      child: Text(
                        widget.service.formType == _ServiceFormType.comingSoon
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
    final networks = ['MTN', 'Airtel', 'Glo', '9mobile'];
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
              onSelected: (_) => setState(() => _network = network),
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
    const amounts = [100, 200, 500, 1000];
    final selectedAmount = int.tryParse(_amountController.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Quick amount', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: AppSpacing.x1),
        Wrap(
          spacing: AppSpacing.x2,
          children: amounts.map((amount) {
            final selected = selectedAmount == amount;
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
                  label: Text('₦$amount'),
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
    final details = <String, String>{'Amount': _amountController.text.trim()};
    switch (widget.service.formType) {
      case _ServiceFormType.transfer:
        details['Recipient type'] = _recipientType;
        details['Account number'] = _targetController.text.trim();
        details['Account name'] = _recipientType == 'Bank'
            ? 'Bank transfer is coming soon'
            : 'Name preview will appear here';
        if (_noteController.text.trim().isNotEmpty) {
          details['Note'] = _noteController.text.trim();
        }
      case _ServiceFormType.electricity:
        details['Disco / provider'] = _provider;
        details['Meter number'] = _targetController.text.trim();
        details['Meter type'] = _meterType;
      case _ServiceFormType.television:
        details['TV provider'] = _provider;
        details['Smartcard number'] = _targetController.text.trim();
        details['Plan'] = _televisionPlan;
      case _ServiceFormType.standard:
        if (widget.service.requiresNetwork) {
          details['Network'] = _network;
        }
        if (_targetController.text.trim().isNotEmpty) {
          details[widget.service.targetLabel] = _targetController.text.trim();
        }
        if (_selectedPlan != null) details['Plan'] = _selectedPlan!.name;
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
            '₦${plan.price}',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: scheme.onPrimaryContainer),
          ),
        ],
      ),
    );
  }
}
