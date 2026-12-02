part of '../main.dart';

class AppLockGate extends StatefulWidget {
  const AppLockGate({
    required this.child,
    this.settingsStore,
    this.pinRepository,
    this.localAuthentication,
    this.onSignOut,
    super.key,
  });

  final Widget child;
  final SettingsStore? settingsStore;
  final PinRepository? pinRepository;
  final LocalAuthentication? localAuthentication;
  final Future<void> Function()? onSignOut;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

void _reportSecurityError(Object error, StackTrace stackTrace, String action) {
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: error,
      stack: stackTrace,
      library: 'app lock',
      context: ErrorDescription('while $action'),
    ),
  );
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late final SettingsStore _settingsStore =
      widget.settingsStore ?? SettingsStore();
  late final PinRepository _pinRepository =
      widget.pinRepository ?? const SecurePinRepository();
  late final LocalAuthentication _localAuthentication =
      widget.localAuthentication ?? LocalAuthentication();

  bool _initialized = false;
  bool _biometricEnabled = false;
  bool _locked = false;
  bool _hasPin = false;
  bool _authenticating = false;
  int _lockTimeoutMinutes = 1;
  int _failedAttempts = 0;
  DateTime? _backgroundedAt;
  DateTime? _localLockExpiresAt;
  String? _errorMessage;
  final _pinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      final biometricEnabled = await _settingsStore.readBiometricEnabled();
      final lockTimeout = await _settingsStore.readLockTimeoutMinutes();
      if (!biometricEnabled) {
        if (mounted) setState(() => _initialized = true);
        return;
      }

      final hasPin = await _pinRepository.hasPin();
      if (!mounted) return;
      setState(() {
        _biometricEnabled = biometricEnabled;
        _hasPin = hasPin;
        _lockTimeoutMinutes = lockTimeout;
        _locked = biometricEnabled;
        _initialized = true;
        if (biometricEnabled && !hasPin) {
          _errorMessage =
              'No transaction PIN is available. Unlock with biometrics or sign out.';
        }
      });
      if (_locked) unawaited(_authenticateWithBiometrics());
    } on PlatformException catch (error, stackTrace) {
      _failClosed(error, stackTrace);
    } on MissingPluginException catch (error, stackTrace) {
      _failClosed(error, stackTrace);
    } on StateError catch (error, stackTrace) {
      _failClosed(error, stackTrace);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (_locked || _authenticating) return;
      _backgroundedAt ??= DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed || !_initialized) return;
    if (_locked || _authenticating) {
      _backgroundedAt = null;
      return;
    }
    unawaited(_handleResume());
  }

  Future<void> _handleResume() async {
    final backgroundedAt = _backgroundedAt;
    _backgroundedAt = null;
    try {
      final biometricEnabled = await _settingsStore.readBiometricEnabled();
      final lockTimeout = await _settingsStore.readLockTimeoutMinutes();
      if (!mounted) return;
      if (!biometricEnabled) {
        setState(() {
          _biometricEnabled = false;
          _lockTimeoutMinutes = lockTimeout;
        });
        return;
      }
      final hasPin = await _pinRepository.hasPin();
      if (!mounted) return;
      setState(() {
        _biometricEnabled = true;
        _hasPin = hasPin;
        _lockTimeoutMinutes = lockTimeout;
      });
      if (!hasPin) {
        setState(() {
          _locked = true;
          _errorMessage =
              'No transaction PIN is available. Unlock with biometrics or sign out.';
        });
        unawaited(_authenticateWithBiometrics());
        return;
      }
    } on PlatformException catch (error, stackTrace) {
      _reportSecurityError(error, stackTrace, 'checking app lock on resume');
      if (mounted) {
        setState(() {
          _locked = true;
          _errorMessage = 'Security settings could not be checked. Try again.';
        });
      }
      return;
    } on MissingPluginException catch (error, stackTrace) {
      _reportSecurityError(error, stackTrace, 'checking app lock on resume');
      if (mounted) {
        setState(() {
          _locked = true;
          _errorMessage = 'Security settings could not be checked. Try again.';
        });
      }
      return;
    } on StateError catch (error, stackTrace) {
      _reportSecurityError(error, stackTrace, 'checking app lock on resume');
      if (mounted) {
        setState(() {
          _locked = true;
          _errorMessage = 'Security settings could not be checked. Try again.';
        });
      }
      return;
    }

    if (backgroundedAt == null || !_biometricEnabled) return;

    final elapsed = DateTime.now().difference(backgroundedAt);
    final shouldLock =
        _lockTimeoutMinutes == 0 ||
        elapsed >= Duration(minutes: _lockTimeoutMinutes);
    if (!shouldLock) return;

    setState(() {
      _locked = true;
      _errorMessage = null;
      _pinController.clear();
    });
    unawaited(_authenticateWithBiometrics());
  }

  void _failClosed(Object error, StackTrace stackTrace) {
    if (!mounted) return;
    setState(() {
      _initialized = true;
      _locked = true;
      _biometricEnabled = true;
      _errorMessage = 'Security settings could not be checked. Try again.';
    });
    _reportSecurityError(error, stackTrace, 'checking app lock settings');
  }

  Future<void> _authenticateWithBiometrics() async {
    if (_authenticating || !_locked) return;
    setState(() {
      _authenticating = true;
      _errorMessage = null;
    });
    try {
      final canCheckBiometrics = await _localAuthentication.canCheckBiometrics;
      final availableBiometrics = canCheckBiometrics
          ? await _localAuthentication.getAvailableBiometrics()
          : const <BiometricType>[];
      if (!mounted) return;
      if (availableBiometrics.isEmpty) {
        setState(() {
          _errorMessage = _hasPin
              ? 'Biometric unlock is unavailable. Enter your transaction PIN.'
              : 'Biometric unlock is unavailable. Sign out to reset app lock, then set a transaction PIN.';
        });
        return;
      }
      final authenticated = await _localAuthentication.authenticate(
        localizedReason: 'Unlock HSK-DATA',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      if (!mounted) return;
      if (authenticated) {
        _unlock();
      } else {
        setState(() {
          _errorMessage = _hasPin
              ? 'Biometric verification was not completed. '
                    'Enter your transaction PIN instead.'
              : 'Biometric verification was not completed. Sign out and contact support.';
        });
      }
    } on LocalAuthException catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage =
              error.description ??
              (_hasPin
                  ? 'Biometric unlock is unavailable. Enter your PIN instead.'
                  : 'Biometric unlock is unavailable. Sign out to reset app lock, then set a transaction PIN.');
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage =
              error.message ??
              (_hasPin
                  ? 'Biometric unlock failed. Enter your PIN.'
                  : 'Biometric unlock failed. Sign out to reset app lock, then set a transaction PIN.');
        });
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _errorMessage = _hasPin
              ? 'Biometric unlock is unavailable. Enter your PIN.'
              : 'Biometric unlock is unavailable. Sign out to reset app lock, then set a transaction PIN.';
        });
      }
    } finally {
      if (mounted) setState(() => _authenticating = false);
    }
  }

  Future<void> _verifyPin() async {
    if (_authenticating || _pinController.text.length != 4) return;
    final expiresAt = _localLockExpiresAt;
    if (expiresAt != null && expiresAt.isAfter(DateTime.now())) {
      setState(() {
        _errorMessage =
            'Too many incorrect attempts. Try again in '
            '${expiresAt.difference(DateTime.now()).inMinutes + 1} minutes.';
      });
      return;
    }
    if (expiresAt != null) {
      _localLockExpiresAt = null;
      _failedAttempts = 0;
    }

    setState(() {
      _authenticating = true;
      _errorMessage = null;
    });
    try {
      final valid = await _pinRepository.verifyPin(_pinController.text);
      if (!mounted) return;
      if (valid) {
        _unlock();
      } else {
        _failedAttempts++;
        _pinController.clear();
        final isLockedOut = _failedAttempts >= 5;
        if (isLockedOut) {
          _localLockExpiresAt = DateTime.now().add(const Duration(minutes: 15));
        }
        setState(() {
          _errorMessage = isLockedOut
              ? 'Too many incorrect attempts. App unlock is paused for 15 minutes.'
              : 'Incorrect PIN. ${5 - _failedAttempts} attempts remaining.';
        });
      }
    } on StateError catch (error) {
      if (!mounted) return;
      _pinController.clear();
      setState(() => _errorMessage = error.message);
    } on PlatformException catch (error, stackTrace) {
      if (!mounted) return;
      _pinController.clear();
      setState(() => _errorMessage = "Can't verify right now, try again.");
      _reportSecurityError(error, stackTrace, 'verifying the app unlock PIN');
    } on MissingPluginException catch (error, stackTrace) {
      if (!mounted) return;
      _pinController.clear();
      setState(() => _errorMessage = "Can't verify right now, try again.");
      _reportSecurityError(error, stackTrace, 'verifying the app unlock PIN');
    } finally {
      if (mounted) setState(() => _authenticating = false);
    }
  }

  void _unlock() {
    _failedAttempts = 0;
    _localLockExpiresAt = null;
    _pinController.clear();
    setState(() {
      _locked = false;
      _errorMessage = null;
    });
  }

  Future<void> _signOutFromLock() async {
    setState(() {
      _authenticating = true;
      _errorMessage = null;
    });
    try {
      await _settingsStore.writeBiometricEnabled(false);
      if (!mounted) return;
      setState(() => _biometricEnabled = false);
      await (widget.onSignOut ?? signOutWithNotificationCleanup)();
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = error.message ?? 'Could not sign out.';
        });
      }
    } on PlatformException catch (error, stackTrace) {
      if (mounted) {
        setState(() {
          _errorMessage =
              error.message ?? 'Could not reset app lock before signing out.';
        });
      }
      _reportSecurityError(
        error,
        stackTrace,
        'resetting app lock before sign out',
      );
    } on MissingPluginException catch (error, stackTrace) {
      if (mounted) {
        setState(() {
          _errorMessage = 'App settings are unavailable. Could not sign out.';
        });
      }
      _reportSecurityError(
        error,
        stackTrace,
        'resetting app lock before sign out',
      );
    } on StateError catch (error) {
      if (mounted) {
        setState(() => _errorMessage = error.message);
      }
    } finally {
      if (mounted) setState(() => _authenticating = false);
    }
  }

  void _retrySecurityCheck() {
    setState(() {
      _initialized = false;
      _locked = false;
      _errorMessage = null;
    });
    unawaited(_initialize());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) return const _LoadingScreen();
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: _locked,
          child: ExcludeSemantics(excluding: _locked, child: widget.child),
        ),
        if (_locked)
          _AppLockScreen(
            pinController: _pinController,
            authenticating: _authenticating,
            biometricEnabled: _biometricEnabled,
            errorMessage: _errorMessage,
            onUnlock: _verifyPin,
            onBiometrics: _authenticateWithBiometrics,
            onSignOut: _signOutFromLock,
            onRetrySecurityCheck: _retrySecurityCheck,
            hasPin: _hasPin,
          ),
      ],
    );
  }
}

class _AppLockScreen extends StatelessWidget {
  const _AppLockScreen({
    required this.pinController,
    required this.authenticating,
    required this.biometricEnabled,
    required this.errorMessage,
    required this.onUnlock,
    required this.onBiometrics,
    required this.onSignOut,
    required this.onRetrySecurityCheck,
    required this.hasPin,
  });

  final TextEditingController pinController;
  final bool authenticating;
  final bool biometricEnabled;
  final String? errorMessage;
  final VoidCallback onUnlock;
  final VoidCallback onBiometrics;
  final VoidCallback onSignOut;
  final VoidCallback onRetrySecurityCheck;
  final bool hasPin;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.contentMaxWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.x6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.lock_rounded, size: 52, color: scheme.primary),
                    const SizedBox(height: AppSpacing.x4),
                    Text(
                      'HSK-DATA is locked',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.x2),
                    Text(
                      hasPin
                          ? 'Unlock with biometrics or enter your transaction PIN.'
                          : 'Unlock with biometrics. If unavailable, sign out to reset app lock.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.x6),
                    if (hasPin)
                      TextField(
                        controller: pinController,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        maxLength: 4,
                        enabled: !authenticating,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => onUnlock(),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        decoration: const InputDecoration(
                          labelText: '4-digit transaction PIN',
                          counterText: '',
                        ),
                      ),
                    if (errorMessage != null) ...[
                      const SizedBox(height: AppSpacing.x2),
                      Text(
                        errorMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.error),
                      ),
                      if (errorMessage!.startsWith(
                        'Security settings could not',
                      )) ...[
                        const SizedBox(height: AppSpacing.x2),
                        TextButton(
                          onPressed: onRetrySecurityCheck,
                          child: const Text('Retry security check'),
                        ),
                      ],
                    ],
                    const SizedBox(height: AppSpacing.x4),
                    if (hasPin)
                      FilledButton(
                        onPressed: authenticating ? null : onUnlock,
                        child: authenticating
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Unlock with PIN'),
                      )
                    else
                      FilledButton(
                        onPressed: authenticating ? null : onSignOut,
                        child: const Text('Sign out and reset app lock'),
                      ),
                    if (biometricEnabled) ...[
                      const SizedBox(height: AppSpacing.x2),
                      OutlinedButton.icon(
                        onPressed: authenticating ? null : onBiometrics,
                        icon: const Icon(Icons.fingerprint_rounded),
                        label: const Text('Try biometrics again'),
                      ),
                    ],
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
