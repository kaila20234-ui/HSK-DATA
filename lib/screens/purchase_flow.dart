part of '../main.dart';

class PurchaseFlowScreen extends StatefulWidget {
  const PurchaseFlowScreen({
    required this.attempt,
    required this.repository,
    required this.pinRepository,
    required this.isTransfer,
    required this.onCompleted,
    super.key,
  });

  final PurchaseAttempt attempt;
  final PurchaseRepository repository;
  final PinRepository pinRepository;
  final bool isTransfer;
  final Future<void> Function() onCompleted;

  @override
  State<PurchaseFlowScreen> createState() => _PurchaseFlowScreenState();
}

class _PurchaseFlowScreenState extends State<PurchaseFlowScreen> {
  PurchaseResult? _result;
  BillerVerificationResult? _billerVerification;
  String? _error;
  bool _processing = false;

  Future<void> _continue() async {
    setState(() {
      _error = null;
      _processing = true;
    });
    try {
      if (_needsBillerVerification && _billerVerification == null) {
        final provider = widget.attempt.details['provider']?.toString() ?? '';
        final verification = widget.attempt.service == 'electricity'
            ? await widget.repository.verifyMeter(
                provider: provider,
                meterNumber:
                    widget.attempt.details['meterNumber']?.toString() ?? '',
                meterType:
                    widget.attempt.details['meterType']?.toString() ?? '',
              )
            : await widget.repository.verifySmartcard(
                provider: provider,
                smartcardNumber:
                    widget.attempt.details['smartcardNumber']?.toString() ?? '',
              );
        if (!mounted) return;
        setState(() => _billerVerification = verification);
        return;
      }
      var hasPin = await widget.pinRepository.hasPin();
      if (!mounted) return;
      if (!hasPin) {
        final created = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => PinSetupScreen(
              hasExistingPin: false,
              repository: widget.pinRepository,
            ),
          ),
        );
        if (created != true) return;
        hasPin = true;
      }
      if (!hasPin) {
        setState(() => _error = 'Set up a transaction PIN before continuing.');
        return;
      }
      if (!mounted) return;
      final pin = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const _PinEntryScreen()),
      );
      if (pin == null) return;

      final result = widget.isTransfer
          ? await widget.repository.createTransfer(
              attempt: widget.attempt,
              pin: pin,
            )
          : await widget.repository.createPurchase(
              attempt: widget.attempt,
              pin: pin,
            );
      if (!mounted) return;
      setState(() => _result = result);
      await widget.onCompleted();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _purchaseErrorMessage(error));
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _retry() async {
    setState(() => _result = null);
    await _continue();
  }

  bool get _needsBillerVerification =>
      !widget.isTransfer &&
      const {'electricity', 'tv'}.contains(widget.attempt.service);

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isTransfer ? 'Confirm transfer' : 'Review purchase'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.x4),
          children: [
            if (result == null) ...[
              Text(
                widget.isTransfer ? 'Review transfer' : 'Review purchase',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.x3),
              AppCard(
                child: Column(
                  children: [
                    for (final entry in widget.attempt.details.entries)
                      if (!{
                        'catalogItemId',
                        'planCode',
                        'amountKobo',
                      }.contains(entry.key))
                        _receiptRow(
                          _prettifyLabel(entry.key),
                          _displayDetail(entry.key, entry.value),
                        ),
                    if (widget.attempt.displayAmountKobo != null)
                      _receiptRow(
                        'Amount',
                        formatKoboAsNaira(widget.attempt.displayAmountKobo!),
                      ),
                  ],
                ),
              ),
              if (_billerVerification case final verification?) ...[
                const SizedBox(height: AppSpacing.x3),
                AppCard(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Verified customer',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: AppSpacing.x1),
                      Text(verification.maskedName),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.x3),
              if (_error != null)
                AppCard(
                  color: scheme.errorContainer,
                  child: Text(
                    _error!,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              const SizedBox(height: AppSpacing.x4),
              if (_processing)
                const Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.x3),
                  child: Text(
                    'Processing securely…',
                    textAlign: TextAlign.center,
                  ),
                ),
              FilledButton(
                onPressed: _processing ? null : _continue,
                child: _processing
                    ? const CircularProgressIndicator()
                    : const Text('Continue to PIN'),
              ),
            ] else ...[
              _resultView(result),
            ],
          ],
        ),
      ),
    );
  }

  Widget _resultView(PurchaseResult result) {
    final successful = result.status == 'success';
    final failed = result.status == 'failed';
    final heading = successful
        ? 'Transaction successful'
        : failed
        ? 'Transaction failed'
        : 'Transaction pending';
    final icon = successful
        ? Icons.check_circle_rounded
        : failed
        ? Icons.error_rounded
        : Icons.hourglass_top_rounded;
    final color = successful
        ? _success
        : failed
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.tertiary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(icon, color: color, size: 64),
        const SizedBox(height: AppSpacing.x3),
        Text(
          heading,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if (!successful && !failed) ...[
          const SizedBox(height: AppSpacing.x2),
          const Text(
            "We're confirming this transaction. Your money is safe.",
            textAlign: TextAlign.center,
          ),
        ],
        if (failed) ...[
          const SizedBox(height: AppSpacing.x2),
          const Text(
            'A refund has been issued to your wallet.',
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: AppSpacing.x4),
        AppCard(
          child: Column(
            children: [
              _receiptRow('Reference', result.reference),
              _receiptRow('Amount', formatKoboAsNaira(result.amountKobo)),
              _receiptRow('Time', result.createdAt.toLocal().toString()),
              _receiptRow('Status', result.status),
              if (result.providerToken != null)
                _receiptRow('Electricity token', result.providerToken!),
              if (result.providerUnits != null)
                _receiptRow('Units', result.providerUnits!),
              if (result.failureReason != null)
                _receiptRow('Reason', result.failureReason!),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x4),
        OutlinedButton(
          onPressed: _processing ? null : _retry,
          child: const Text('Retry this attempt'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }

  Widget _receiptRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.x2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(width: AppSpacing.x2),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ],
      ),
    );
  }

  String _displayDetail(String key, Object? value) {
    if (key == 'amountKobo' && value is int) {
      return formatKoboAsNaira(value);
    }
    if (value is Map || value is List) return value.toString();
    return value?.toString() ?? '';
  }

  String _prettifyLabel(String value) {
    return value
        .replaceAllMapped(RegExp(r'([A-Z])'), (match) => ' ${match[1]}')
        .replaceAll('_', ' ')
        .trim()
        .split(' ')
        .map(
          (word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
        .join(' ');
  }

  String _purchaseErrorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      final message = error.message ?? '';
      if (error.code == 'failed-precondition' &&
          message.toLowerCase().contains('balance')) {
        return 'Insufficient wallet balance.';
      }
      if (error.code == 'invalid-argument') {
        return message.isEmpty ? 'Check the details and try again.' : message;
      }
      if (error.code == 'resource-exhausted' &&
          message.toLowerCase().contains('pin')) {
        return message;
      }
      if (error.code == 'permission-denied' ||
          message.toLowerCase().contains('pin')) {
        return 'Incorrect PIN. Please try again.';
      }
      if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
        return "Can't verify right now, try again. Check your activity before retrying.";
      }
      return message.isEmpty
          ? "The transaction couldn't be completed. Try again."
          : message;
    }
    if (error is FirebaseAuthException ||
        error is PlatformException ||
        error is SocketException) {
      return "Can't verify right now, try again.";
    }
    return error is StateError
        ? error.message
        : "The transaction couldn't be completed. Try again.";
  }
}

class _PinEntryScreen extends StatefulWidget {
  const _PinEntryScreen();

  @override
  State<_PinEntryScreen> createState() => _PinEntryScreenState();
}

class _PinEntryScreenState extends State<_PinEntryScreen> {
  String _digits = '';

  void _append(String digit) {
    if (_digits.length == 4) return;
    setState(() => _digits += digit);
    if (_digits.length == 4) {
      Navigator.of(context).pop(_digits);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enter transaction PIN')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x6),
          child: Column(
            children: [
              const Text(
                'Enter your 4-digit PIN to authorize this transaction.',
              ),
              const SizedBox(height: AppSpacing.x4),
              Text('●' * _digits.length + '○' * (4 - _digits.length)),
              const SizedBox(height: AppSpacing.x6),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 3,
                  childAspectRatio: 1.6,
                  children: [
                    for (var digit = 1; digit <= 9; digit++)
                      TextButton(
                        onPressed: () => _append('$digit'),
                        child: Text('$digit'),
                      ),
                    const SizedBox.shrink(),
                    TextButton(
                      onPressed: () => _append('0'),
                      child: const Text('0'),
                    ),
                    IconButton(
                      tooltip: 'Delete last digit',
                      onPressed: _digits.isEmpty
                          ? null
                          : () => setState(
                              () => _digits = _digits.substring(
                                0,
                                _digits.length - 1,
                              ),
                            ),
                      icon: const Icon(Icons.backspace_outlined),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
