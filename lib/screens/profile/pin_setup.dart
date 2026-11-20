part of '../../main.dart';

enum _PinSetupPhase { verifyCurrent, enterNew, confirmNew, completed }

class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({
    required this.hasExistingPin,
    required this.repository,
    super.key,
  });

  final bool hasExistingPin;
  final PinRepository repository;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  late _PinSetupPhase _phase = widget.hasExistingPin
      ? _PinSetupPhase.verifyCurrent
      : _PinSetupPhase.enterNew;
  String _digits = '';
  String? _currentPin;
  String? _newPin;
  String? _errorMessage;
  bool _working = false;

  String get _prompt => switch (_phase) {
    _PinSetupPhase.verifyCurrent => 'Enter your current PIN',
    _PinSetupPhase.enterNew =>
      widget.hasExistingPin
          ? 'Enter your new 4-digit PIN'
          : 'Create a 4-digit PIN',
    _PinSetupPhase.confirmNew => 'Confirm your new PIN',
    _PinSetupPhase.completed => 'Your PIN is ready',
  };

  void _enterDigit(String digit) {
    if (_working || _phase == _PinSetupPhase.completed || _digits.length == 4) {
      return;
    }
    setState(() {
      _digits += digit;
      _errorMessage = null;
    });
  }

  void _deleteDigit() {
    if (_working || _digits.isEmpty) return;
    setState(() {
      _digits = _digits.substring(0, _digits.length - 1);
      _errorMessage = null;
    });
  }

  Future<void> _continue() async {
    if (_digits.length != 4 || _working) return;
    final value = _digits;
    setState(() => _working = true);
    try {
      switch (_phase) {
        case _PinSetupPhase.verifyCurrent:
          if (!await widget.repository.verifyPin(value)) {
            setState(() {
              _digits = '';
              _errorMessage = 'That PIN does not match. Try again.';
            });
            return;
          }
          setState(() {
            _currentPin = value;
            _phase = _PinSetupPhase.enterNew;
            _digits = '';
          });
        case _PinSetupPhase.enterNew:
          setState(() {
            _newPin = value;
            _phase = _PinSetupPhase.confirmNew;
            _digits = '';
          });
        case _PinSetupPhase.confirmNew:
          if (value != _newPin) {
            setState(() {
              _newPin = null;
              _phase = _PinSetupPhase.enterNew;
              _digits = '';
              _errorMessage = 'PINs do not match. Create your PIN again.';
            });
            return;
          }
          if (widget.hasExistingPin) {
            final currentPin = _currentPin;
            if (currentPin == null) {
              throw StateError('Verify your current PIN before changing it.');
            }
            await widget.repository.changePin(
              currentPin: currentPin,
              newPin: value,
            );
          } else {
            await widget.repository.savePin(value);
          }
          setState(() {
            _phase = _PinSetupPhase.completed;
            _digits = '';
            _errorMessage = null;
          });
        case _PinSetupPhase.completed:
          break;
      }
    } on PlatformException catch (error) {
      setState(() {
        _digits = '';
        _errorMessage = error.message ?? 'Secure storage is unavailable.';
      });
    } on MissingPluginException catch (error) {
      setState(() {
        _digits = '';
        _errorMessage = 'Secure storage is unavailable: ${error.message}';
      });
    } on StateError catch (error) {
      setState(() {
        _digits = '';
        _errorMessage = error.message;
      });
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Widget _pinDots(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '${_digits.length} of 4 PIN digits entered',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(4, (index) {
          final filled = index < _digits.length;
          return AnimatedContainer(
            duration: AppMotion.duration(
              context,
              const Duration(milliseconds: 160),
            ),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: filled ? scheme.primary : Colors.transparent,
              shape: BoxShape.circle,
              border: Border.all(
                color: filled ? scheme.primary : scheme.outline,
                width: 1.5,
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _keypadButton(String value) {
    return SizedBox(
      height: AppSize.touchTarget,
      child: GlowEffect(
        color: Theme.of(context).colorScheme.primary,
        intensity: 0.14,
        mode: GlowMode.onPress,
        radius: BorderRadius.circular(AppRadius.medium),
        enabled: !_working,
        child: FilledButton.tonal(
          onPressed: _working ? null : () => _enterDigit(value),
          style: FilledButton.styleFrom(
            padding: EdgeInsets.zero,
            textStyle: Theme.of(context).textTheme.titleLarge,
          ),
          child: Text(value),
        ),
      ),
    );
  }

  Widget _keypad(BuildContext context) {
    final buttons = <Widget>[
      _keypadButton('1'),
      _keypadButton('2'),
      _keypadButton('3'),
      _keypadButton('4'),
      _keypadButton('5'),
      _keypadButton('6'),
      _keypadButton('7'),
      _keypadButton('8'),
      _keypadButton('9'),
      const SizedBox(height: AppSize.touchTarget),
      _keypadButton('0'),
      SizedBox(
        height: AppSize.touchTarget,
        child: GlowEffect(
          color: Theme.of(context).colorScheme.primary,
          intensity: 0.14,
          mode: GlowMode.onPress,
          radius: BorderRadius.circular(AppRadius.pill),
          enabled: !_working,
          child: IconButton(
            tooltip: 'Delete last PIN digit',
            onPressed: _working ? null : _deleteDigit,
            icon: const Icon(Icons.backspace_outlined),
          ),
        ),
      ),
    ];

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      crossAxisSpacing: AppSpacing.x3,
      mainAxisSpacing: AppSpacing.x2,
      childAspectRatio: 2.2,
      children: buttons,
    );
  }

  Widget _completedState(BuildContext context) {
    return Column(
      children: [
        AnimatedEntry(
          child: CircleAvatar(
            radius: AppSize.brandMark,
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            child: Icon(
              Icons.check_rounded,
              size: AppSize.largeIcon * 2,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x4),
        Text(
          'Transaction PIN saved',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.x2),
        Text(
          'Your PIN is stored securely. Signed-in PIN checks are verified by '
          'HSK-DATA; preview PINs are stored on this device. Five incorrect '
          'attempts temporarily lock server verification.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.x6),
        SizedBox(
          width: double.infinity,
          child: GlowEffect(
            color: _success,
            intensity: 0.35,
            mode: GlowMode.selected,
            radius: BorderRadius.circular(AppRadius.medium),
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Done'),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ShineEffectScope(
      slots: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.hasExistingPin ? 'Change PIN' : 'Set PIN'),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.x4),
                child: _phase == _PinSetupPhase.completed
                    ? _completedState(context)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _prompt,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: AppSpacing.x2),
                          Text(
                            'Your 4-digit PIN is never shown on screen.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (widget.hasExistingPin) ...[
                            const SizedBox(height: AppSpacing.x1),
                            Text(
                              'Forgot your PIN? Contact support for help.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: AppSpacing.x6),
                          _pinDots(context),
                          AnimatedSize(
                            duration: AppMotion.duration(
                              context,
                              const Duration(milliseconds: 180),
                            ),
                            curve: Curves.easeOutCubic,
                            child: _errorMessage == null
                                ? const SizedBox(height: AppSpacing.x4)
                                : Padding(
                                    padding: const EdgeInsets.only(
                                      top: AppSpacing.x3,
                                    ),
                                    child: Text(
                                      _errorMessage!,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.error,
                                      ),
                                    ),
                                  ),
                          ),
                          _keypad(context),
                          const SizedBox(height: AppSpacing.x4),
                          EffectButton(
                            enabled: _digits.length == 4 && !_working,
                            color: Theme.of(context).colorScheme.primary,
                            glowIntensity: 0.45,
                            shineMode: ShineTriggerMode.idle,
                            child: FilledButton(
                              onPressed: _digits.length == 4 && !_working
                                  ? _continue
                                  : null,
                              child: _working
                                  ? const SizedBox.square(
                                      dimension: AppSize.mediumIcon,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      _phase == _PinSetupPhase.confirmNew
                                          ? 'Confirm PIN'
                                          : 'Continue',
                                    ),
                            ),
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
