part of '../main.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.firebaseReady});

  final bool firebaseReady;

  @override
  Widget build(BuildContext context) {
    if (!firebaseReady) return const _FirebaseSetupScreen();

    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }
        if (snapshot.hasError) {
          return _AuthErrorScreen(
            message: 'Authentication is unavailable: ${snapshot.error}',
          );
        }
        final user = snapshot.data;
        if (user == null) return const _PhoneSignInScreen();
        return _AccountProvisioningScreen(user: user);
      },
    );
  }
}

class _FirebaseSetupScreen extends StatelessWidget {
  const _FirebaseSetupScreen();

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _BrandMark(),
          const SizedBox(height: AppSpacing.x4),
          Text(
            'HSK-DATA is being set up',
            style: AppTextStyles.setupHeadline.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.x1),
          Text(
            'Live services are not configured yet. We will not show sample '
            'balances, pretend transactions, or simulated payment plans.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.x4),
          const _LiveServicesChecklist(),
        ],
      ),
    );
  }
}

class _PhoneSignInScreen extends StatefulWidget {
  const _PhoneSignInScreen();

  @override
  State<_PhoneSignInScreen> createState() => _PhoneSignInScreenState();
}

class _PhoneSignInScreenState extends State<_PhoneSignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  final _codeDigitControllers = List.generate(
    6,
    (_) => TextEditingController(),
  );
  final _codeFocusNodes = List.generate(6, (_) => FocusNode());
  String? _verificationId;
  int? _resendingToken;
  String? _errorMessage;
  bool _busy = false;
  bool _passwordMode = true;
  int _resendSeconds = 0;
  Timer? _resendTimer;

  String get _normalizedPhone =>
      _phoneController.text.replaceAll(RegExp(r'\s+'), '');

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phoneController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    for (final controller in _codeDigitControllers) {
      controller.dispose();
    }
    for (final focusNode in _codeFocusNodes) {
      focusNode.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final waitingForCode = _verificationId != null;
    return _AuthScaffold(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AnimatedEntry(child: _BrandMark(assetPath: 'assets/2.png')),
            const SizedBox(height: AppSpacing.x8),
            Text(
              waitingForCode
                  ? 'Check your messages'
                  : _passwordMode
                  ? 'Welcome back.'
                  : 'Your money, made simpler.',
              style: Theme.of(context).textTheme.displaySmall,
            ),
            const SizedBox(height: AppSpacing.x2),
            Text(
              waitingForCode
                  ? 'Enter the verification code we sent to '
                        '$_normalizedPhone.'
                  : _passwordMode
                  ? 'Sign in with your phone number and password. SMS is only '
                        'needed to create an account or recover access.'
                  : 'Verify your phone number by SMS to create an account or '
                        'recover your password.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.x6),
            if (!waitingForCode)
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  hintText: '+2348012345678',
                  prefixIcon: Icon(Icons.phone_android_rounded),
                ),
                validator: (value) {
                  final phone = (value ?? '').replaceAll(RegExp(r'\s+'), '');
                  if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) {
                    return 'Enter a valid number with country code, e.g. +2348012345678.';
                  }
                  return null;
                },
              ),
            if (!waitingForCode && _passwordMode)
              TextFormField(
                controller: _passwordController,
                obscureText: true,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Enter your password.';
                  }
                  return null;
                },
              ),
            if (waitingForCode)
              FormField<String>(
                validator: (_) {
                  if (_codeController.text.trim().length != 6) {
                    return 'Enter the 6-digit code from your SMS.';
                  }
                  return null;
                },
                builder: (field) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '6-digit verification code',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.x2),
                    Row(
                      children: List.generate(6, (index) {
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: index == 5 ? 0 : AppSpacing.x1,
                            ),
                            child: TextField(
                              controller: _codeDigitControllers[index],
                              focusNode: _codeFocusNodes[index],
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              maxLength: 1,
                              style: Theme.of(context).textTheme.headlineSmall,
                              decoration: const InputDecoration(
                                counterText: '',
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: AppSpacing.x4,
                                ),
                              ),
                              onChanged: (value) {
                                final digit = value.isEmpty
                                    ? ''
                                    : value.substring(value.length - 1);
                                if (_codeDigitControllers[index].text !=
                                    digit) {
                                  _codeDigitControllers[index].text = digit;
                                }
                                _codeController.text = _codeDigitControllers
                                    .map((controller) => controller.text)
                                    .join();
                                field.didChange(_codeController.text);
                                if (digit.isNotEmpty && index < 5) {
                                  _codeFocusNodes[index + 1].requestFocus();
                                } else if (digit.isEmpty && index > 0) {
                                  _codeFocusNodes[index - 1].requestFocus();
                                }
                              },
                            ),
                          ),
                        );
                      }),
                    ),
                    AnimatedSize(
                      duration: AppMotion.duration(
                        context,
                        const Duration(milliseconds: 180),
                      ),
                      curve: Curves.easeOutCubic,
                      child: field.hasError
                          ? Padding(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.x1,
                              ),
                              child: Text(
                                field.errorText!,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            AnimatedSwitcher(
              duration: AppMotion.duration(
                context,
                const Duration(milliseconds: 180),
              ),
              child: _errorMessage == null
                  ? const SizedBox.shrink(key: ValueKey('no-auth-error'))
                  : Padding(
                      key: const ValueKey('auth-error'),
                      padding: const EdgeInsets.only(top: AppSpacing.x3),
                      child: _authNotice(
                        context: context,
                        icon: Icons.error_outline_rounded,
                        title: 'Could not verify your number',
                        message: _errorMessage!,
                        isError: true,
                      ),
                    ),
            ),
            const SizedBox(height: AppSpacing.x4),
            SizedBox(
              width: double.infinity,
              child: AppButton(
                staggerIndex: 0,
                onPressed: _busy
                    ? null
                    : waitingForCode
                    ? _verifyCode
                    : _passwordMode
                    ? _signInWithPassword
                    : _sendCode,
                isLoading: _busy,
                label: waitingForCode
                    ? 'Verify and continue'
                    : _passwordMode
                    ? 'Sign in'
                    : 'Send SMS code',
              ),
            ),
            if (!waitingForCode) ...[
              const SizedBox(height: AppSpacing.x1),
              Center(
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _passwordMode = !_passwordMode;
                          _errorMessage = null;
                        }),
                  child: Text(
                    _passwordMode
                        ? 'New here or forgot your password? Verify by SMS'
                        : 'Already have a password? Sign in',
                  ),
                ),
              ),
            ],
            if (!waitingForCode &&
                canUseDevSignIn(
                  isDebugBuild: kDebugMode,
                  useEmulators: useFirebaseEmulators,
                )) ...[
              const SizedBox(height: AppSpacing.x2),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _devSignIn,
                  icon: const Icon(Icons.developer_mode_rounded),
                  label: const Text('Dev sign-in (emulator only)'),
                ),
              ),
            ],
            if (waitingForCode) ...[
              const SizedBox(height: AppSpacing.x2),
              Center(
                child: EffectButton(
                  enabled: !_busy && _resendSeconds == 0,
                  color: Theme.of(context).colorScheme.secondary,
                  glowIntensity: 0.18,
                  shineMode: ShineTriggerMode.onPress,
                  child: TextButton(
                    onPressed: _busy || _resendSeconds > 0 ? null : _sendCode,
                    child: Text(
                      _resendSeconds > 0
                          ? 'Resend code in ${_resendSeconds}s'
                          : 'Resend code',
                    ),
                  ),
                ),
              ),
              Center(
                child: EffectButton(
                  enabled: !_busy,
                  color: Theme.of(context).colorScheme.secondary,
                  glowIntensity: 0.18,
                  shineMode: ShineTriggerMode.onPress,
                  child: TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _verificationId = null;
                            _errorMessage = null;
                          }),
                    child: const Text('Change phone number'),
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.x3),
            Center(
              child: Text(
                'Your phone is verified before an account is created.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
      } else if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  Future<void> _sendCode() async {
    if (_verificationId == null && !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
    });

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: _normalizedPhone,
        forceResendingToken: _resendingToken,
        verificationCompleted: (credential) async {
          await _signInWithCredential(credential);
        },
        verificationFailed: (error) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _errorMessage = error.message ?? error.code;
          });
        },
        codeSent: (verificationId, resendToken) {
          if (!mounted) return;
          setState(() {
            _verificationId = verificationId;
            _resendingToken = resendToken;
            _busy = false;
          });
          _startResendTimer();
        },
        codeAutoRetrievalTimeout: (verificationId) {
          if (!mounted) return;
          setState(() {
            _verificationId = verificationId;
            _busy = false;
          });
        },
        timeout: const Duration(seconds: 60),
      );
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMessage = error.message ?? error.code;
      });
    }
  }

  Future<void> _verifyCode() async {
    if (!_formKey.currentState!.validate()) return;
    final verificationId = _verificationId;
    if (verificationId == null) return;
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: _codeController.text.trim(),
    );
    await _signInWithCredential(credential);
  }

  Future<void> _signInWithPassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    try {
      final response = await FirebaseFunctions.instance
          .httpsCallable('signInWithCustomerPassword')
          .call<Map<String, dynamic>>({
            'phoneNumber': _normalizedPhone,
            'password': _passwordController.text,
          });
      final customToken = response.data['customToken'];
      if (customToken is! String || customToken.isEmpty) {
        throw StateError('The sign-in service returned an invalid response.');
      }
      await FirebaseAuth.instance.signInWithCustomToken(customToken);
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMessage =
            error.message ?? 'Phone number or password is incorrect.';
      });
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMessage = error.message ?? error.code;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMessage = 'Could not sign in: $error';
      });
    }
  }

  Future<void> _devSignIn() async {
    if (!canUseDevSignIn(
      isDebugBuild: kDebugMode,
      useEmulators: useFirebaseEmulators,
    )) {
      throw StateError(
        'Dev sign-in is available only in debug builds using Firebase emulators.',
      );
    }
    setState(() {
      _busy = true;
      _errorMessage = null;
    });

    const email = 'dev@hsk-data.local';
    const password = 'hsk-data-emulator-only';
    final auth = FirebaseAuth.instance;
    try {
      try {
        await auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      } on FirebaseAuthException catch (error) {
        if (error.code != 'email-already-in-use') rethrow;
        await auth.signInWithEmailAndPassword(email: email, password: password);
      }
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMessage = error.message ?? error.code;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMessage = error.message ?? error.code;
      });
    }
  }

  Future<void> _signInWithCredential(AuthCredential credential) async {
    if (mounted) {
      setState(() {
        _busy = true;
        _errorMessage = null;
      });
    }
    try {
      await FirebaseAuth.instance.signInWithCredential(credential);
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMessage = error.message ?? error.code;
      });
    }
  }
}

class _LiveServicesChecklist extends StatelessWidget {
  const _LiveServicesChecklist();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = [
      (
        title: 'Firebase project',
        detail: 'Phone verification, authentication, and secure server.',
      ),
      (
        title: 'Airtime and bill provider',
        detail: 'VTPass or another provider account and API access.',
      ),
      (
        title: 'Payments and banking partner',
        detail:
            'A payment processor plus a licensed virtual-account provider '
            'for bank transfers.',
      ),
      (
        title: 'Secure server configuration',
        detail: 'Provider credentials stored server-side, never in the app.',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.x3),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Required before launch',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.x2),
          ...items.asMap().entries.map((entry) {
            final index = entry.key;
            final item = entry.value;
            return Padding(
              padding: EdgeInsets.only(
                bottom: index == items.length - 1 ? 0 : AppSpacing.x2,
              ),
              child: AnimatedEntry(
                delay: Duration(milliseconds: 50 * (index + 1)),
                child: _SetupRequirement(
                  title: item.title,
                  detail: item.detail,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _SetupRequirement extends StatelessWidget {
  const _SetupRequirement({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedScale(
          duration: AppMotion.duration(
            context,
            const Duration(milliseconds: 180),
          ),
          scale: 1,
          curve: Curves.easeOutCubic,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Icon(
              Icons.check_rounded,
              size: 13,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.x2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                  fontSize: AppTextStyles.labelSmall.fontSize,
                ),
              ),
              const SizedBox(height: AppSpacing.x1),
              Text(detail, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ShineEffectScope(
      slots: 2,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.x6,
                vertical: AppSpacing.x8,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSize.contentMaxWidth,
                ),
                child: AnimatedEntry(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({this.assetPath});

  final String? assetPath;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (assetPath != null) {
      return Semantics(
        image: true,
        label: 'HSK-DATA',
        child: Image.asset(
          assetPath!,
          width: 380,
          height: 112,
          fit: BoxFit.cover,
        ),
      );
    }
    return Row(
      children: [
        Container(
          width: AppSize.brandMark,
          height: AppSize.brandMark,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(AppRadius.medium),
          ),
          child: Icon(
            Icons.account_balance_wallet_rounded,
            color: scheme.onPrimary,
          ),
        ),
        const SizedBox(width: AppSpacing.x3),
        Text(
          'HSK-DATA',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(letterSpacing: -0.4),
        ),
      ],
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSize.loadingContentMaxWidth,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AnimatedEntry(
                  child: Image(
                    image: AssetImage('assets/3.png'),
                    width: 112,
                    height: 112,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: AppSpacing.x4),
                const ShimmerBox(
                  width: AppSize.loadingTitleWidth,
                  height: AppSize.loadingTitleHeight,
                ),
                const SizedBox(height: AppSpacing.x2),
                const ShimmerBox(
                  width: AppSize.loadingDescriptionWidth,
                  height: AppSize.loadingDescriptionHeight,
                ),
                const SizedBox(height: AppSpacing.x6),
                const ShimmerBox(
                  width: double.infinity,
                  height: AppSize.loadingButtonHeight,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthErrorScreen extends StatelessWidget {
  const _AuthErrorScreen({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _BrandMark(),
          const SizedBox(height: AppSpacing.x8),
          Text(
            'Account setup needs attention',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.x3),
          _authNotice(
            context: context,
            icon: Icons.error_outline_rounded,
            title: 'We could not finish setup',
            message: message,
            isError: true,
          ),
          const SizedBox(height: AppSpacing.x3),
          if (onRetry != null) ...[
            SizedBox(
              width: double.infinity,
              child: AppButton(
                staggerIndex: 0,
                onPressed: onRetry,
                label: 'Retry',
              ),
            ),
            const SizedBox(height: AppSpacing.x2),
          ],
          EffectButton(
            color: Theme.of(context).colorScheme.error,
            glowIntensity: 0.2,
            shineMode: ShineTriggerMode.onPress,
            child: TextButton(
              onPressed: signOutWithNotificationCleanup,
              child: const Text('Sign out'),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _authNotice({
  required BuildContext context,
  required IconData icon,
  required String title,
  required String message,
  bool isError = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  final color = isError ? scheme.error : scheme.primary;
  return Container(
    padding: const EdgeInsets.all(AppSpacing.x4),
    decoration: BoxDecoration(
      color: isError ? scheme.errorContainer : scheme.primaryContainer,
      borderRadius: BorderRadius.circular(AppRadius.medium),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: AppSize.mediumIcon),
        const SizedBox(width: AppSpacing.x3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: isError
                      ? scheme.onErrorContainer
                      : scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                  fontSize: AppTextStyles.labelSmall.fontSize,
                ),
              ),
              const SizedBox(height: AppSpacing.x1),
              Text(
                message,
                style: TextStyle(
                  color: isError
                      ? scheme.onErrorContainer
                      : scheme.onPrimaryContainer,
                  fontSize: AppTextStyles.bodySmall.fontSize,
                  height: AppTextStyles.bodySmall.height,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
