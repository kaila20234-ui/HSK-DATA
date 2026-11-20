part of '../main.dart';

typedef _ProvisionedAccount = ({
  String accountNumber,
  String phoneNumber,
  bool isNewAccount,
  bool hasPassword,
  bool passwordRecoverySession,
});

class _AccountProvisioningScreen extends StatefulWidget {
  const _AccountProvisioningScreen({required this.user});

  final User user;

  @override
  State<_AccountProvisioningScreen> createState() =>
      _AccountProvisioningScreenState();
}

class _AccountProvisioningScreenState
    extends State<_AccountProvisioningScreen> {
  late Future<_ProvisionedAccount> _profile = _createOrLoadProfile();
  bool _welcomeContinued = false;
  bool _passwordSetupCompleted = false;

  Future<_ProvisionedAccount> _createOrLoadProfile() async {
    final response = await FirebaseFunctions.instance
        .httpsCallable('ensureAccountProfile')
        .call<Map<String, dynamic>>();
    final accountNumber = response.data['accountNumber'];
    final phoneNumber = response.data['phoneNumber'];
    final isNewAccount = response.data['isNewAccount'];
    if (accountNumber is! String ||
        phoneNumber is! String ||
        isNewAccount is! bool) {
      throw StateError('The account service returned an invalid profile.');
    }

    final isDevEmulatorAccount =
        useFirebaseEmulators && widget.user.phoneNumber == null;
    final passwordStatus = await FirebaseFunctions.instance
        .httpsCallable('customerPasswordStatus')
        .call<Map<String, dynamic>>();
    final hasPassword = passwordStatus.data['hasPassword'];
    if (hasPassword is! bool) {
      throw StateError('The password service returned an invalid status.');
    }

    final token = await widget.user.getIdTokenResult();
    final firebaseClaims = token.claims?['firebase'];
    final signInProvider = firebaseClaims is Map
        ? firebaseClaims['sign_in_provider']
        : null;
    return (
      accountNumber: accountNumber,
      phoneNumber: phoneNumber,
      isNewAccount: isNewAccount,
      hasPassword: hasPassword || isDevEmulatorAccount,
      passwordRecoverySession:
          signInProvider == 'phone' && !isDevEmulatorAccount,
    );
  }

  void _retryProvisioning() {
    setState(() {
      _profile = _createOrLoadProfile();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_ProvisionedAccount>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }
        if (snapshot.hasError) {
          return _AuthErrorScreen(
            message: 'Could not create your account profile: ${snapshot.error}',
            onRetry: _retryProvisioning,
          );
        }

        final profile = snapshot.requireData;
        final isDevEmulatorAccount =
            useFirebaseEmulators && widget.user.phoneNumber == null;
        if (!isDevEmulatorAccount &&
            (!profile.hasPassword ||
                (profile.passwordRecoverySession &&
                    !_passwordSetupCompleted))) {
          return _CustomerPasswordSetupScreen(
            isRecovery: profile.hasPassword,
            onPasswordSaved: () =>
                setState(() => _passwordSetupCompleted = true),
          );
        }
        if (!profile.isNewAccount || _welcomeContinued) {
          return AppLockGate(
            child: HskDataShell(
              phoneNumber: isDevEmulatorAccount
                  ? null
                  : widget.user.phoneNumber ?? profile.phoneNumber,
              accountNumber: profile.accountNumber,
              isPreview: false,
            ),
          );
        }
        return _AccountReadyScreen(
          accountNumber: profile.accountNumber,
          phoneNumber: isDevEmulatorAccount
              ? null
              : widget.user.phoneNumber ?? profile.phoneNumber,
          isDevEmulatorAccount: isDevEmulatorAccount,
          onContinue: () => setState(() => _welcomeContinued = true),
        );
      },
    );
  }
}

class _CustomerPasswordSetupScreen extends StatefulWidget {
  const _CustomerPasswordSetupScreen({
    required this.isRecovery,
    required this.onPasswordSaved,
  });

  final bool isRecovery;
  final VoidCallback onPasswordSaved;

  @override
  State<_CustomerPasswordSetupScreen> createState() =>
      _CustomerPasswordSetupScreenState();
}

class _CustomerPasswordSetupScreenState
    extends State<_CustomerPasswordSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _savePassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await FirebaseFunctions.instance
          .httpsCallable('setCustomerPassword')
          .call<Map<String, dynamic>>({'password': _passwordController.text});
      final customToken = response.data['customToken'];
      if (customToken is! String || customToken.isEmpty) {
        throw StateError('The password service returned an invalid session.');
      }
      await FirebaseAuth.instance.signInWithCustomToken(customToken);
      widget.onPasswordSaved();
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        setState(() => _error = error.message ?? error.code);
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not save password: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
    child: Form(
      key: _formKey,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _BrandMark(assetPath: 'assets/2.png'),
          const SizedBox(height: AppSpacing.x8),
          Text(
            widget.isRecovery ? 'Reset your password' : 'Create your password',
            style: Theme.of(context).textTheme.displaySmall,
          ),
          const SizedBox(height: AppSpacing.x2),
          Text(
            'Set a password for phone-number sign-in. You won’t need an SMS '
            'code for ordinary sign-ins.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.x6),
          TextFormField(
            controller: _passwordController,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(
              labelText: 'Password',
              helperText:
                  'At least 10 characters, including a letter and number.',
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
            validator: (value) {
              if (value == null ||
                  value.length < 10 ||
                  value.length > 128 ||
                  value.trim() != value ||
                  !RegExp(r'[A-Za-z]').hasMatch(value) ||
                  !RegExp(r'\d').hasMatch(value)) {
                return 'Use 10–128 characters with at least one letter and number.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.x3),
          TextFormField(
            controller: _confirmController,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(
              labelText: 'Confirm password',
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
            validator: (value) => value != _passwordController.text
                ? 'Passwords do not match.'
                : null,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.x3),
            _authNotice(
              context: context,
              icon: Icons.error_outline_rounded,
              title: 'Could not save password',
              message: _error!,
              isError: true,
            ),
          ],
          const SizedBox(height: AppSpacing.x6),
          SizedBox(
            width: double.infinity,
            child: AppButton(
              staggerIndex: 0,
              onPressed: _busy ? null : _savePassword,
              isLoading: _busy,
              label: widget.isRecovery ? 'Save new password' : 'Set password',
            ),
          ),
          Center(
            child: TextButton.icon(
              onPressed: _busy ? null : signOutWithNotificationCleanup,
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sign out'),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AccountReadyScreen extends StatelessWidget {
  const _AccountReadyScreen({
    required this.accountNumber,
    required this.isDevEmulatorAccount,
    required this.onContinue,
    this.phoneNumber,
  });

  final String accountNumber;
  final String? phoneNumber;
  final bool isDevEmulatorAccount;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedEntry(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              child: Image.asset(
                'assets/1.png',
                width: 144,
                height: 144,
                fit: BoxFit.cover,
                semanticLabel: 'HSK-DATA account mark',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.x8),
          Text(
            isDevEmulatorAccount
                ? 'Dev test account (emulator)'
                : 'Phone verified',
            style: Theme.of(context).textTheme.displaySmall,
          ),
          const SizedBox(height: AppSpacing.x3),
          Text(
            isDevEmulatorAccount
                ? 'Your local emulator test account is ready.'
                : 'Your HSK-DATA account profile is ready.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.x4),
          AnimatedEntry(
            delay: const Duration(milliseconds: 80),
            child: _AccountIdentifiers(
              accountNumber: accountNumber,
              phoneNumber: phoneNumber,
            ),
          ),
          const SizedBox(height: AppSpacing.x6),
          SizedBox(
            width: double.infinity,
            child: AppButton(
              staggerIndex: 0,
              onPressed: onContinue,
              label: 'Continue',
            ),
          ),
          Center(
            child: EffectButton(
              color: Theme.of(context).colorScheme.secondary,
              glowIntensity: 0.2,
              shineMode: ShineTriggerMode.onPress,
              child: TextButton.icon(
                onPressed: signOutWithNotificationCleanup,
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Sign out'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountIdentifiers extends StatefulWidget {
  const _AccountIdentifiers({required this.accountNumber, this.phoneNumber});

  final String accountNumber;
  final String? phoneNumber;

  @override
  State<_AccountIdentifiers> createState() => _AccountIdentifiersState();
}

class _AccountIdentifiersState extends State<_AccountIdentifiers> {
  bool _copied = false;
  Timer? _copyResetTimer;

  @override
  void dispose() {
    _copyResetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'HSK-DATA account ID',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: AppSpacing.x1),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  widget.accountNumber,
                  style: Theme.of(
                    context,
                  ).textTheme.headlineSmall?.copyWith(letterSpacing: 0.5),
                ),
              ),
              GlowEffect(
                color: Theme.of(context).colorScheme.primary,
                intensity: 0.14,
                mode: GlowMode.onPress,
                radius: BorderRadius.circular(AppRadius.pill),
                child: IconButton(
                  tooltip: _copied ? 'Account ID copied' : 'Copy account ID',
                  onPressed: _copyAccountId,
                  icon: AnimatedSwitcher(
                    duration: AppMotion.duration(
                      context,
                      const Duration(milliseconds: 180),
                    ),
                    child: Icon(
                      _copied ? Icons.check_rounded : Icons.copy_rounded,
                      key: ValueKey(_copied),
                    ),
                  ),
                ),
              ),
            ],
          ),
          AnimatedSwitcher(
            duration: AppMotion.duration(
              context,
              const Duration(milliseconds: 180),
            ),
            child: _copied
                ? Text(
                    'Copied',
                    key: const ValueKey('copied'),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('not-copied')),
          ),
          if (widget.phoneNumber != null) ...[
            const Divider(height: AppSpacing.x6),
            Text(
              'Verified phone number',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.x1),
            Text(
              widget.phoneNumber!,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
          const SizedBox(height: AppSpacing.x3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: AppSize.smallIcon,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.x2),
              Expanded(
                child: Text(
                  'This is an HSK-DATA identifier, not a bank-issued account.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _copyAccountId() async {
    await Clipboard.setData(ClipboardData(text: widget.accountNumber));
    if (!mounted) return;
    _copyResetTimer?.cancel();
    setState(() => _copied = true);
    _copyResetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }
}
