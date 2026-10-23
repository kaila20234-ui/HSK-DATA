part of '../main.dart';

enum GlowMode { onPress, onFocus, pulsing, selected }

class GlowEffect extends StatefulWidget {
  const GlowEffect({
    required this.child,
    required this.color,
    this.intensity = 0.5,
    this.mode = GlowMode.onPress,
    this.radius = BorderRadius.zero,
    this.enabled = true,
    super.key,
  }) : assert(intensity >= 0 && intensity <= 1);

  final Widget child;
  final Color color;
  final double intensity;
  final GlowMode mode;
  final BorderRadiusGeometry radius;
  final bool enabled;

  @override
  State<GlowEffect> createState() => _GlowEffectState();
}

class _GlowEffectState extends State<GlowEffect>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _pulseController;
  bool _pressed = false;
  bool _focused = false;
  bool _appIsActive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SettingsStore.reduceVisualEffectsNotifier.addListener(_updatePulse);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _updatePulse());
  }

  @override
  void didUpdateWidget(covariant GlowEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode == GlowMode.pulsing && oldWidget.mode != GlowMode.pulsing) {
      _updatePulse();
    } else if (oldWidget.mode == GlowMode.pulsing &&
        widget.mode != GlowMode.pulsing) {
      _pulseController.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SettingsStore.reduceVisualEffectsNotifier.removeListener(_updatePulse);
    _pulseController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsActive = state == AppLifecycleState.resumed;
    _updatePulse();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updatePulse();
  }

  @override
  void didChangeMetrics() {
    _updatePulse();
  }

  void _updatePulse() {
    if (!mounted) return;
    final shouldRun =
        widget.mode == GlowMode.pulsing &&
        widget.enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        !SettingsStore.reduceVisualEffectsNotifier.value &&
        _appIsActive &&
        TickerMode.valuesOf(context).enabled;
    if (shouldRun) {
      if (_pulseController.isAnimating) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final allowRun =
            widget.mode == GlowMode.pulsing &&
            widget.enabled &&
            !MediaQuery.disableAnimationsOf(context) &&
            !SettingsStore.reduceVisualEffectsNotifier.value &&
            _appIsActive &&
            TickerMode.valuesOf(context).enabled;
        if (!allowRun || _pulseController.isAnimating) return;
        _pulseController.repeat(reverse: true);
      });
      return;
    }
    if (_pulseController.isAnimating) {
      _pulseController.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SettingsStore.reduceVisualEffectsNotifier,
      builder: (context, reduceVisualEffects, _) {
        final systemReducedMotion = MediaQuery.disableAnimationsOf(context);
        final selected =
            widget.enabled &&
            switch (widget.mode) {
              GlowMode.onPress => _pressed,
              GlowMode.onFocus => _focused,
              GlowMode.pulsing || GlowMode.selected => true,
            };
        return Listener(
          onPointerDown: widget.mode == GlowMode.onPress
              ? (_) => setState(() => _pressed = true)
              : null,
          onPointerUp: widget.mode == GlowMode.onPress
              ? (_) => setState(() => _pressed = false)
              : null,
          onPointerCancel: widget.mode == GlowMode.onPress
              ? (_) => setState(() => _pressed = false)
              : null,
          child: Focus(
            onFocusChange: widget.mode == GlowMode.onFocus
                ? (focused) => setState(() => _focused = focused)
                : null,
            child: AnimatedBuilder(
              animation: widget.mode == GlowMode.pulsing
                  ? _pulseController
                  : const AlwaysStoppedAnimation(0),
              builder: (context, child) {
                final pulseFactor = systemReducedMotion
                    ? 0.2
                    : widget.mode == GlowMode.pulsing
                    ? 0.55 + (_pulseController.value * 0.45)
                    : 1.0;
                final active =
                    widget.enabled &&
                    !reduceVisualEffects &&
                    (selected || systemReducedMotion);
                final brightness = Theme.of(context).brightness;
                final lightMode = brightness == Brightness.light;
                final opacityScale =
                    (lightMode ? 0.18 : 0.34) *
                    (systemReducedMotion ? 0.35 : 1);
                final strength = active ? widget.intensity * pulseFactor : 0.0;
                final tint = lightMode
                    ? Color.lerp(widget.color, Colors.black, 0.12)!
                    : widget.color;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: widget.radius,
                    boxShadow: strength == 0
                        ? const []
                        : [
                            BoxShadow(
                              color: tint.withValues(
                                alpha: opacityScale * strength,
                              ),
                              blurRadius: 16 + 12 * strength,
                              spreadRadius: 2 * strength,
                            ),
                            BoxShadow(
                              color: tint.withValues(
                                alpha: opacityScale * strength * 0.55,
                              ),
                              blurRadius: 28,
                              spreadRadius: 0,
                            ),
                          ],
                  ),
                  child: child,
                );
              },
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}
