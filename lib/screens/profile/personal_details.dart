part of '../../main.dart';

class PersonalDetailsScreen extends StatefulWidget {
  const PersonalDetailsScreen({
    required this.controller,
    required this.accountNumber,
    this.isDevelopmentAccount = false,
    this.phoneNumber,
    super.key,
  });

  final ProfileController controller;
  final String accountNumber;
  final bool isDevelopmentAccount;
  final String? phoneNumber;

  @override
  State<PersonalDetailsScreen> createState() => _PersonalDetailsScreenState();
}

class _PersonalDetailsScreenState extends State<PersonalDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  DateTime? _dateOfBirth;
  String? _gender;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  static const _genderOptions = <String, String>{
    'female': 'Female',
    'male': 'Male',
    'non_binary': 'Non-binary',
    'prefer_not_to_say': 'Prefer not to say',
  };

  @override
  void initState() {
    super.initState();
    _loadProfileFromController();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _loadProfileFromController() {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final profile = widget.controller.profile;
    if (profile == null) {
      setState(() {
        _loadError = 'Your profile is not available. Please try again.';
        _loading = false;
      });
      return;
    }
    _fullNameController.text = profile.fullName;
    _emailController.text = profile.email ?? '';
    _addressController.text = profile.address ?? '';
    _dateOfBirth = profile.dateOfBirth;
    _gender = profile.gender?.isEmpty == true ? null : profile.gender;
    setState(() => _loading = false);
  }

  String? _validateFullName(String? value) {
    final name = value?.trim() ?? '';
    if (name.length < 2 || name.length > 80) {
      return 'Enter a name between 2 and 80 characters.';
    }
    if (!RegExp(
      r"^[\p{L}\p{M}][\p{L}\p{M}\p{Zs}.'-]{1,79}$",
      unicode: true,
    ).hasMatch(name)) {
      return 'Use letters, spaces, apostrophes, periods or hyphens.';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return null;
    if (email.length > 254 ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(email)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  String? _validateAddress(String? value) {
    final address = value?.trim() ?? '';
    if (address.length > 120) return 'Address must be 120 characters or less.';
    if (address.isNotEmpty &&
        !RegExp(
          r"^[\p{L}\p{M}\p{N}\p{Zs},.'#/-]+$",
          unicode: true,
        ).hasMatch(address)) {
      return 'Use letters, numbers and standard address punctuation.';
    }
    return null;
  }

  Future<void> _selectDateOfBirth() async {
    final today = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(today.year - 18, today.month, 1),
      firstDate: DateTime(1900),
      lastDate: today,
      helpText: 'Select your date of birth',
    );
    if (selected != null && mounted) {
      setState(() => _dateOfBirth = selected);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    try {
      await widget.controller.updateProfile(
        ProfileDetails(
          fullName: _fullNameController.text.trim(),
          email: _emailController.text.trim(),
          dateOfBirth: _dateOfBirth,
          gender: _gender ?? '',
          address: _addressController.text.trim(),
          phoneNumber: widget.phoneNumber,
          accountNumber: widget.accountNumber,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      _showError(error.message ?? 'Could not save your details.');
    } on StateError catch (error) {
      if (!mounted) return;
      _showError(error.message);
    } catch (error) {
      if (!mounted) return;
      _showError('Could not save your details: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).colorScheme.error,
          content: Text(message),
        ),
      );
  }

  String _dateLabel(BuildContext context) {
    if (_dateOfBirth == null) return 'Select date of birth';
    return MaterialLocalizations.of(context).formatMediumDate(_dateOfBirth!);
  }

  Widget _loadingState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ShimmerBox(width: double.infinity, height: 58),
        const SizedBox(height: AppSpacing.x4),
        const ShimmerBox(width: double.infinity, height: 58),
        const SizedBox(height: AppSpacing.x4),
        const ShimmerBox(width: double.infinity, height: 58),
        const SizedBox(height: AppSpacing.x4),
        const ShimmerBox(width: double.infinity, height: 58),
      ],
    );
  }

  Widget _errorState() {
    return AppCard(
      child: Column(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            color: Theme.of(context).colorScheme.error,
            size: AppSize.largeIcon,
          ),
          const SizedBox(height: AppSpacing.x2),
          Text(
            _loadError ?? 'Could not load your profile.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.x3),
          OutlinedButton.icon(
            onPressed: _loadProfileFromController,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ShineEffectScope(
      slots: 2,
      child: Scaffold(
        appBar: AppBar(title: const Text('Personal details')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.contentMaxWidth,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.x4),
                child: _loading
                    ? _loadingState()
                    : _loadError != null
                    ? _errorState()
                    : Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Keep your information up to date.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: AppSpacing.x4),
                            TextFormField(
                              controller: _fullNameController,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              maxLength: 80,
                              decoration: const InputDecoration(
                                labelText: 'Full name',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                              validator: _validateFullName,
                            ),
                            const SizedBox(height: AppSpacing.x3),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              maxLength: 254,
                              decoration: const InputDecoration(
                                labelText: 'Email (optional)',
                                prefixIcon: Icon(Icons.email_outlined),
                              ),
                              validator: _validateEmail,
                            ),
                            const SizedBox(height: AppSpacing.x3),
                            Semantics(
                              button: true,
                              label: 'Date of birth, ${_dateLabel(context)}',
                              child: GlowEffect(
                                color: Theme.of(context).colorScheme.primary,
                                intensity: 0.14,
                                mode: GlowMode.onPress,
                                radius: BorderRadius.circular(AppRadius.medium),
                                child: OutlinedButton.icon(
                                  onPressed: _selectDateOfBirth,
                                  icon: const Icon(
                                    Icons.calendar_month_rounded,
                                  ),
                                  label: Text(_dateLabel(context)),
                                  style: OutlinedButton.styleFrom(
                                    alignment: Alignment.centerLeft,
                                    minimumSize: const Size.fromHeight(
                                      AppSize.touchTarget,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.x4,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.x3),
                            DropdownButtonFormField<String>(
                              initialValue: _gender,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Gender (optional)',
                                prefixIcon: Icon(Icons.wc_rounded),
                              ),
                              items: _genderOptions.entries
                                  .map(
                                    (entry) => DropdownMenuItem(
                                      value: entry.key,
                                      child: Text(entry.value),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) =>
                                  setState(() => _gender = value),
                            ),
                            const SizedBox(height: AppSpacing.x3),
                            TextFormField(
                              controller: _addressController,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              maxLength: 120,
                              decoration: const InputDecoration(
                                labelText: 'State / address (optional)',
                                prefixIcon: Icon(Icons.location_on_outlined),
                              ),
                              validator: _validateAddress,
                            ),
                            const SizedBox(height: AppSpacing.x3),
                            if (widget.isDevelopmentAccount)
                              const InputDecorator(
                                decoration: InputDecoration(
                                  labelText: 'Phone number',
                                  prefixIcon: Icon(Icons.phone_android_rounded),
                                ),
                                child: Text(
                                  'Not collected for a development account',
                                ),
                              )
                            else
                              TextFormField(
                                initialValue:
                                    widget.phoneNumber ?? 'Not available',
                                readOnly: true,
                                decoration: const InputDecoration(
                                  labelText: 'Verified phone number',
                                  prefixIcon: Icon(Icons.phone_android_rounded),
                                  suffixIcon: Icon(Icons.lock_outline_rounded),
                                ),
                              ),
                            const SizedBox(height: AppSpacing.x3),
                            TextFormField(
                              initialValue: widget.accountNumber,
                              readOnly: true,
                              decoration: const InputDecoration(
                                labelText: 'HSK-DATA account ID',
                                prefixIcon: Icon(Icons.badge_outlined),
                                suffixIcon: Icon(Icons.lock_outline_rounded),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.x6),
                            EffectButton(
                              enabled: !_saving,
                              color: Theme.of(context).colorScheme.primary,
                              glowIntensity: 0.45,
                              shineMode: ShineTriggerMode.idle,
                              child: FilledButton(
                                onPressed: _saving ? null : _save,
                                child: _saving
                                    ? const SizedBox.square(
                                        dimension: AppSize.mediumIcon,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Save changes'),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
