part of '../main.dart';

class GlowIcon extends StatefulWidget {
  const GlowIcon({
    required this.icon,
    this.color,
    this.size = AppSize.largeIcon,
    this.glowColor,
    this.intensity = 0.5,
    this.shine = true,
    super.key,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final Color? glowColor;
  final double intensity;
  final bool shine;

  @override
  State<GlowIcon> createState() => _GlowIconState();
}

class _GlowIconState extends State<GlowIcon>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _pulseController;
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updatePulse();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsActive = state == AppLifecycleState.resumed;
    _updatePulse();
  }

  void _updatePulse() {
    if (!mounted) return;
    final shouldRun =
        _appIsActive &&
        !MediaQuery.disableAnimationsOf(context) &&
        !SettingsStore.reduceVisualEffectsNotifier.value &&
        TickerMode.valuesOf(context).enabled;
    if (shouldRun) {
      if (_pulseController.isAnimating) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final allowRun =
            _appIsActive &&
            !MediaQuery.disableAnimationsOf(context) &&
            !SettingsStore.reduceVisualEffectsNotifier.value &&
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
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SettingsStore.reduceVisualEffectsNotifier.removeListener(_updatePulse);
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SettingsStore.reduceVisualEffectsNotifier,
      builder: (context, reduceVisualEffects, _) {
        final scheme = Theme.of(context).colorScheme;
        final iconColor = widget.color ?? scheme.primary;
        final glowColor = widget.glowColor ?? iconColor;
        final systemReducedMotion = MediaQuery.disableAnimationsOf(context);
        final showGlow = !reduceVisualEffects;
        final glowOpacity = Theme.of(context).brightness == Brightness.light
            ? 0.14
            : 0.24;

        return RepaintBoundary(
          child: AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              final pulse = systemReducedMotion
                  ? 0.35
                  : 0.6 + _pulseController.value * 0.4;
              final diameter = widget.size * 1.9;
              return SizedBox.square(
                dimension: diameter,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (showGlow)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              glowColor.withValues(
                                alpha: glowOpacity * widget.intensity * pulse,
                              ),
                              glowColor.withValues(alpha: 0),
                            ],
                          ),
                        ),
                        child: SizedBox.square(dimension: diameter),
                      ),
                    if (widget.shine &&
                        !systemReducedMotion &&
                        !reduceVisualEffects)
                      Positioned.fill(
                        child: ShineEffect(
                          triggerMode: ShineTriggerMode.idle,
                          enabled: true,
                          radius: BorderRadius.circular(diameter / 2),
                          child: Icon(
                            widget.icon,
                            color: iconColor,
                            size: widget.size,
                          ),
                        ),
                      )
                    else
                      Icon(widget.icon, color: iconColor, size: widget.size),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}
