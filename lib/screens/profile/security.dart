part of '../../main.dart';

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({
    required this.phoneNumber,
    required this.pinRepository,
    required this.settingsStore,
    this.localAuthentication,
    super.key,
  });

  final String phoneNumber;
  final PinRepository pinRepository;
  final SettingsStore settingsStore;
  final LocalAuthentication? localAuthentication;

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  late final LocalAuthentication _localAuthentication =
      widget.localAuthentication ?? LocalAuthentication();
  bool _loading = true;
  bool _hasPin = false;
  bool _biometricsAvailable = false;
  bool _biometricEnabled = false;
  bool _updatingBiometrics = false;
  int _lockTimeout = 1;
  String? _loadError;
  String? _biometricUnavailableMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<bool> _checkBiometrics() async {
    try {
      final supported = await _localAuthentication.canCheckBiometrics;
      final biometrics = await _localAuthentication.getAvailableBiometrics();
      if (supported && biometrics.isNotEmpty) return true;
      _biometricUnavailableMessage =
          'Biometric unlock is not set up on this device.';
    } on LocalAuthException catch (error) {
      _biometricUnavailableMessage = error.description;
    } on PlatformException catch (error) {
      _biometricUnavailableMessage =
          error.message ?? 'Biometric unlock is unavailable.';
    } on MissingPluginException {
      _biometricUnavailableMessage =
          'Biometric unlock is unavailable on this platform.';
    }
    return false;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final hasPin = await widget.pinRepository.hasPin();
      final biometricEnabled = await widget.settingsStore
          .readBiometricEnabled();
      final lockTimeout = await widget.settingsStore.readLockTimeoutMinutes();
      final biometricsAvailable = await _checkBiometrics();
      if (!mounted) return;
      setState(() {
        _hasPin = hasPin;
        _biometricEnabled = biometricsAvailable && biometricEnabled;
        _lockTimeout = [0, 1, 5].contains(lockTimeout) ? lockTimeout : 1;
        _biometricsAvailable = biometricsAvailable;
        _loading = false;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.message ?? 'Secure settings are unavailable.';
        _loading = false;
      });
    } on MissingPluginException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Secure settings are unavailable: ${error.message}';
        _loading = false;
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _openPinSetup() async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PinSetupScreen(
          hasExistingPin: _hasPin,
          repository: widget.pinRepository,
        ),
      ),
    );
    if (!mounted || updated != true) return;
    setState(() => _hasPin = true);
    _showMessage('Transaction PIN saved securely.');
  }

  Future<void> _changeBiometric(bool enabled) async {
    if (enabled && !_biometricsAvailable) return;
    if (enabled && !_hasPin) {
      _showMessage('Create a transaction PIN before enabling app lock.');
      return;
    }
    setState(() => _updatingBiometrics = true);
    try {
      if (enabled) {
        final authenticated = await _localAuthentication.authenticate(
          localizedReason: 'Enable biometric unlock for HSK-DATA',
          biometricOnly: true,
          persistAcrossBackgrounding: true,
        );
        if (!authenticated) {
          _showMessage('Biometric setup was not completed.');
          return;
        }
      }
      await widget.settingsStore.writeBiometricEnabled(enabled);
      if (mounted) setState(() => _biometricEnabled = enabled);
    } on LocalAuthException catch (error) {
      _showMessage(error.description ?? 'Biometric authentication failed.');
    } on PlatformException catch (error) {
      _showMessage(error.message ?? 'Biometric unlock could not be changed.');
    } on MissingPluginException {
      _showMessage('Biometric unlock is unavailable on this platform.');
    } on StateError catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _updatingBiometrics = false);
    }
  }

  Future<void> _changeLockTimeout(int? minutes) async {
    if (minutes == null) return;
    final previous = _lockTimeout;
    setState(() => _lockTimeout = minutes);
    try {
      await widget.settingsStore.writeLockTimeoutMinutes(minutes);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _lockTimeout = previous);
      _showMessage(error.message ?? 'Could not save the app lock timeout.');
    } on MissingPluginException {
      if (mounted) setState(() => _lockTimeout = previous);
      _showMessage('App settings are unavailable on this platform.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _loadingState() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShimmerBox(width: double.infinity, height: 78),
        SizedBox(height: AppSpacing.x3),
        ShimmerBox(width: double.infinity, height: 78),
        SizedBox(height: AppSpacing.x3),
        ShimmerBox(width: double.infinity, height: 78),
      ],
    );
  }

  Widget _errorState() {
    return AppCard(
      child: Column(
        children: [
          Icon(
            Icons.lock_outline_rounded,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: AppSpacing.x2),
          Text(
            _loadError ?? 'Security settings could not be loaded.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.x3),
          OutlinedButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _securitySettings() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _groupHeading(context, 'TRANSACTION SECURITY'),
        AppCard(
          padding: EdgeInsets.zero,
          child: PressableScale(
            child: GlowEffect(
              color: scheme.primary,
              intensity: 0.15,
              mode: GlowMode.onPress,
              radius: BorderRadius.circular(AppRadius.medium),
              child: ListTile(
                minVerticalPadding: AppSpacing.x2,
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(Icons.pin_rounded, color: scheme.primary),
                ),
                title: Text(
                  _hasPin ? 'Change transaction PIN' : 'Create transaction PIN',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                subtitle: const Text(
                  'A 4-digit PIN verified securely by HSK-DATA',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _openPinSetup,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x3),
        AppCard(
          padding: EdgeInsets.zero,
          child: SwitchListTile.adaptive(
            minVerticalPadding: AppSpacing.x2,
            title: const Text('Biometric unlock'),
            subtitle: Text(
              !_hasPin
                  ? 'Create a transaction PIN before enabling app lock'
                  : _biometricsAvailable
                  ? 'Use an enrolled biometric on this device'
                  : _biometricUnavailableMessage ??
                        'Biometrics are unavailable on this device.',
            ),
            value: _biometricEnabled,
            onChanged: _biometricsAvailable && _hasPin && !_updatingBiometrics
                ? _changeBiometric
                : null,
            secondary: Icon(Icons.fingerprint_rounded, color: scheme.primary),
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
        _groupHeading(context, 'APP LOCK'),
        AppCard(
          child: DropdownButtonFormField<int>(
            initialValue: _lockTimeout,
            decoration: const InputDecoration(
              labelText: 'Lock timeout',
              prefixIcon: Icon(Icons.timer_outlined),
            ),
            items: const [
              DropdownMenuItem(value: 0, child: Text('Immediately')),
              DropdownMenuItem(value: 1, child: Text('After 1 minute')),
              DropdownMenuItem(value: 5, child: Text('After 5 minutes')),
            ],
            onChanged: _changeLockTimeout,
          ),
        ),
        const SizedBox(height: AppSpacing.x2),
        Text(
          'App lock activates when biometric unlock is enabled. If biometrics '
          'are unavailable or canceled, use your transaction PIN.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.x6),
        _groupHeading(context, 'ACTIVE SIGN-IN'),
        AppCard(
          child: Column(
            children: [
              _securityInfoRow(
                context,
                Icons.phone_android_rounded,
                'Phone number',
                widget.phoneNumber,
              ),
              const Divider(height: AppSpacing.x6),
              _securityInfoRow(
                context,
                Icons.devices_rounded,
                'Signed in on',
                'This device',
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x4),
        Text(
          'HSK-DATA verifies signed-in PINs on the server. Five incorrect '
          'attempts lock verification for 15 minutes. Local PIN data is used '
          'only in the no-Firebase preview.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Security')),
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
                  : _securitySettings(),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _groupHeading(BuildContext context, String title) {
  return Padding(
    padding: const EdgeInsets.only(left: AppSpacing.x2, bottom: AppSpacing.x1),
    child: Text(
      title,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        letterSpacing: 1.1,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

Widget _securityInfoRow(
  BuildContext context,
  IconData icon,
  String label,
  String value,
) {
  return Row(
    children: [
      Icon(icon, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: AppSpacing.x3),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            Text(value, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    ],
  );
}
