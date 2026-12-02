part of '../main.dart';

abstract interface class WalletFundingCheckoutLauncher {
  Future<bool> open(Uri authorizationUrl);
}

class UrlLauncherWalletFundingCheckoutLauncher
    implements WalletFundingCheckoutLauncher {
  const UrlLauncherWalletFundingCheckoutLauncher();

  @override
  Future<bool> open(Uri authorizationUrl) =>
      launchUrl(authorizationUrl, mode: LaunchMode.inAppBrowserView);
}

enum _WalletFundingState {
  editing,
  initializing,
  openingCheckout,
  pending,
  verifying,
  success,
  failure,
}

class AddMoneyScreen extends StatefulWidget {
  const AddMoneyScreen({
    super.key,
    required this.repository,
    required this.onFundingConfirmed,
    this.checkoutLauncher = const UrlLauncherWalletFundingCheckoutLauncher(),
  });

  final WalletFundingRepository repository;
  final Future<void> Function() onFundingConfirmed;
  final WalletFundingCheckoutLauncher checkoutLauncher;

  @override
  State<AddMoneyScreen> createState() => _AddMoneyScreenState();
}

class _AddMoneyScreenState extends State<AddMoneyScreen>
    with WidgetsBindingObserver {
  final _amountController = TextEditingController();
  WalletFundingAttempt? _attempt;
  WalletFundingInitialization? _funding;
  _WalletFundingState _state = _WalletFundingState.editing;
  String? _errorMessage;
  bool _checkoutWasOpened = false;
  bool _verificationInProgress = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _amountController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _checkoutWasOpened &&
        _funding != null) {
      _checkoutWasOpened = false;
      unawaited(_verifyFunding());
    }
  }

  int? _amountKobo() {
    final value = _amountController.text.trim();
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value)) return null;
    final parts = value.split('.');
    final naira = int.tryParse(parts.first);
    if (naira == null) return null;
    final koboText = parts.length == 1 ? '00' : parts.last.padRight(2, '0');
    final kobo = int.tryParse(koboText);
    if (kobo == null) return null;
    final total = naira * 100 + kobo;
    if (total < walletFundingMinAmountKobo ||
        total > walletFundingMaxAmountKobo) {
      return null;
    }
    return total;
  }

  Future<void> _startOrRetryFunding() async {
    final amountKobo = _amountKobo();
    if (amountKobo == null) {
      setState(() {
        _state = _WalletFundingState.failure;
        _errorMessage = 'Enter an amount from ₦100 to ₦100,000.';
      });
      return;
    }

    if (_funding != null && _attempt?.amountKobo == amountKobo) {
      await _openCheckout();
      return;
    }

    final previousAttempt = _attempt;
    _attempt =
        previousAttempt != null && previousAttempt.amountKobo == amountKobo
        ? previousAttempt
        : WalletFundingAttempt(amountKobo: amountKobo);
    setState(() {
      _state = _WalletFundingState.initializing;
      _errorMessage = null;
      _funding = null;
    });
    try {
      final funding = await widget.repository.initializeWalletFunding(
        attempt: _attempt!,
      );
      if (!mounted) return;
      setState(() {
        _funding = funding;
        _state = _WalletFundingState.pending;
      });
      await _openCheckout();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _state = _WalletFundingState.failure;
        _errorMessage =
            'Could not start wallet funding. Retry to safely continue this attempt.';
      });
    }
  }

  Future<void> _openCheckout() async {
    final funding = _funding;
    if (funding == null) return;
    setState(() {
      _state = _WalletFundingState.openingCheckout;
      _errorMessage = null;
    });
    try {
      final opened = await widget.checkoutLauncher.open(
        funding.authorizationUrl,
      );
      if (!mounted) return;
      if (!opened) {
        setState(() {
          _state = _WalletFundingState.failure;
          _errorMessage =
              'Could not open Paystack checkout. Your funding request is still pending.';
        });
        return;
      }
      _checkoutWasOpened = true;
      setState(() => _state = _WalletFundingState.pending);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _state = _WalletFundingState.failure;
        _errorMessage =
            'Could not open Paystack checkout. Your funding request is still pending.';
      });
    }
  }

  Future<void> _verifyFunding() async {
    final funding = _funding;
    if (funding == null || _verificationInProgress) return;
    _verificationInProgress = true;
    setState(() {
      _state = _WalletFundingState.verifying;
      _errorMessage = null;
    });
    try {
      final credited = await widget.repository.verifyWalletFunding(
        reference: funding.reference,
      );
      if (!mounted) return;
      if (credited) {
        await widget.onFundingConfirmed();
        if (!mounted) return;
        setState(() => _state = _WalletFundingState.success);
      } else {
        setState(() => _state = _WalletFundingState.pending);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _state = _WalletFundingState.failure;
        _errorMessage =
            'We could not confirm the payment yet. Check again in a moment.';
      });
    } finally {
      _verificationInProgress = false;
    }
  }

  void _startAnotherAttempt() {
    setState(() {
      _amountController.clear();
      _attempt = null;
      _funding = null;
      _state = _WalletFundingState.editing;
      _errorMessage = null;
    });
  }

  String get _statusMessage => switch (_state) {
    _WalletFundingState.editing => 'Add money securely with Paystack.',
    _WalletFundingState.initializing => 'Preparing your secure payment…',
    _WalletFundingState.openingCheckout =>
      'Opening Paystack checkout securely…',
    _WalletFundingState.pending =>
      'Payment is pending confirmation. Your wallet has not been credited yet.',
    _WalletFundingState.verifying => 'Confirming payment with Paystack…',
    _WalletFundingState.success => 'Payment confirmed. Your wallet is updated.',
    _WalletFundingState.failure =>
      _errorMessage ?? 'Wallet funding could not be completed.',
  };

  @override
  Widget build(BuildContext context) {
    final busy =
        _state == _WalletFundingState.initializing ||
        _state == _WalletFundingState.openingCheckout ||
        _state == _WalletFundingState.verifying;
    final amountKobo = _amountKobo();
    final fundingStarted = _funding != null;
    final stateColor = _state == _WalletFundingState.success
        ? _success
        : _state == _WalletFundingState.failure
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final actionLabel = _state == _WalletFundingState.failure && fundingStarted
        ? 'Retry checkout'
        : 'Continue to Paystack';

    return Scaffold(
      appBar: AppBar(title: const Text('Add money')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.x4),
          children: [
            Text(
              'Fund your wallet',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.x2),
            Text(
              'Enter an amount between ₦100 and ₦100,000. Your wallet is credited only after Paystack confirms payment.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.x4),
            TextField(
              key: const ValueKey('wallet-funding-amount'),
              controller: _amountController,
              enabled: !busy && !fundingStarted,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₦ ',
                hintText: '100.00',
                helperText: 'Minimum ₦100 · Maximum ₦100,000',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            if (amountKobo != null)
              Text(
                'You will pay ${formatKoboAsNaira(amountKobo)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            const SizedBox(height: AppSpacing.x3),
            Semantics(
              liveRegion: true,
              child: Container(
                key: const ValueKey('wallet-funding-status'),
                padding: const EdgeInsets.all(AppSpacing.x3),
                decoration: BoxDecoration(
                  color: stateColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                ),
                child: Text(
                  _statusMessage,
                  style: TextStyle(color: stateColor),
                ),
              ),
            ),
            if (_state == _WalletFundingState.success) ...[
              const SizedBox(height: AppSpacing.x3),
              const Text('Your updated wallet balance is available now.'),
            ],
            const SizedBox(height: AppSpacing.x4),
            if (!fundingStarted && _state != _WalletFundingState.success)
              FilledButton(
                onPressed: busy ? null : _startOrRetryFunding,
                child: busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(actionLabel),
              ),
            if (fundingStarted &&
                _state != _WalletFundingState.success &&
                _state != _WalletFundingState.pending &&
                _state != _WalletFundingState.verifying &&
                _state != _WalletFundingState.openingCheckout) ...[
              FilledButton(
                onPressed: busy ? null : _openCheckout,
                child: Text(actionLabel),
              ),
            ],
            if (fundingStarted &&
                _state != _WalletFundingState.success &&
                _state != _WalletFundingState.verifying) ...[
              const SizedBox(height: AppSpacing.x2),
              OutlinedButton(
                onPressed: busy ? null : _verifyFunding,
                child: const Text('Check payment status'),
              ),
            ],
            if (_state == _WalletFundingState.success) ...[
              FilledButton(
                onPressed: _startAnotherAttempt,
                child: const Text('Add more money'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
