part of '../main.dart';

enum ShineTriggerMode { onPress, idle, both }

class ShineEffectScope extends StatefulWidget {
  const ShineEffectScope({
    required this.child,
    this.slots = 1,
    this.staggerStep = const Duration(milliseconds: 600),
    super.key,
  }) : assert(slots > 0);

  final Widget child;
  final int slots;
  final Duration staggerStep;

  @override
  State<ShineEffectScope> createState() => _ShineEffectScopeState();
}

class _ShineEffectScopeState extends State<ShineEffectScope>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _appIsActive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SettingsStore.reduceVisualEffectsNotifier.addListener(_updateTicker);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(days: 1),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateTicker());
  }

  @override
  void didUpdateWidget(covariant ShineEffectScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slots != widget.slots ||
        oldWidget.staggerStep != widget.staggerStep) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appIsActive = state == AppLifecycleState.resumed;
    _updateTicker();
  }

  void _updateTicker() {
    if (!mounted) return;
    final shouldRun =
        _appIsActive &&
        !MediaQuery.disableAnimationsOf(context) &&
        !SettingsStore.reduceVisualEffectsNotifier.value &&
        TickerMode.valuesOf(context).enabled;
    if (shouldRun) {
      if (_controller.isAnimating) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final allowRun =
            _appIsActive &&
            !MediaQuery.disableAnimationsOf(context) &&
            !SettingsStore.reduceVisualEffectsNotifier.value &&
            TickerMode.valuesOf(context).enabled;
        if (!allowRun || _controller.isAnimating) return;
        _controller.repeat();
      });
      return;
    }
    if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateTicker();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SettingsStore.reduceVisualEffectsNotifier.removeListener(_updateTicker);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ShineEffectScopeData(
      animation: _controller.view,
      slots: widget.slots,
      staggerStep: widget.staggerStep,
      child: widget.child,
    );
  }
}

class _ShineEffectScopeData extends InheritedWidget {
  const _ShineEffectScopeData({
    required this.animation,
    required this.slots,
    required this.staggerStep,
    required super.child,
  });

  final Animation<double> animation;
  final int slots;
  final Duration staggerStep;

  static _ShineEffectScopeData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ShineEffectScopeData>();

  @override
  bool updateShouldNotify(_ShineEffectScopeData oldWidget) =>
      animation != oldWidget.animation ||
      slots != oldWidget.slots ||
      staggerStep != oldWidget.staggerStep;
}

class ShineEffect extends StatefulWidget {
  const ShineEffect({
    required this.child,
    this.duration = const Duration(milliseconds: 900),
    this.interval = const Duration(seconds: 4),
    this.triggerMode = ShineTriggerMode.onPress,
    this.enabled = true,
    this.sweepOnPress = true,
    this.radius = BorderRadius.zero,
    this.staggerIndex = 0,
    this.startOnMount = false,
    this.triggerKey,
    super.key,
  }) : assert(staggerIndex >= 0);

  final Widget child;
  final Duration duration;
  final Duration interval;
  final ShineTriggerMode triggerMode;
  final bool enabled;
  final bool sweepOnPress;
  final BorderRadiusGeometry radius;
  final int staggerIndex;
  final bool startOnMount;
  final Object? triggerKey;

  @override
  State<ShineEffect> createState() => _ShineEffectState();
}

class _ShineEffectState extends State<ShineEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressController;
  bool _mountSweepStarted = false;
  bool get _usesPress =>
      widget.triggerMode == ShineTriggerMode.onPress ||
      widget.triggerMode == ShineTriggerMode.both;

  bool get _usesIdle =>
      widget.triggerMode == ShineTriggerMode.idle ||
      widget.triggerMode == ShineTriggerMode.both;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(vsync: this);
  }

  @override
  void didUpdateWidget(covariant ShineEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _pressController.duration = widget.duration;
    }
    if (oldWidget.triggerKey != widget.triggerKey &&
        widget.triggerKey != null) {
      _startPressSweep();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_mountSweepStarted && widget.startOnMount) {
      _mountSweepStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startPressSweep();
      });
    }
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _startPressSweep() {
    if (widget.enabled &&
        _usesPress &&
        !MediaQuery.disableAnimationsOf(context) &&
        !SettingsStore.reduceVisualEffectsNotifier.value) {
      _pressController
        ..duration = widget.duration
        ..forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SettingsStore.reduceVisualEffectsNotifier,
      builder: (context, reduceVisualEffects, _) {
        final reducedMotion =
            MediaQuery.disableAnimationsOf(context) || reduceVisualEffects;
        final scope = _usesIdle && !reducedMotion
            ? _ShineEffectScopeData.maybeOf(context)
            : null;
        final radius = widget.radius;

        return Listener(
          onPointerDown: widget.enabled && widget.sweepOnPress
              ? (_) {
                  _startPressSweep();
                }
              : null,
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: radius,
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  widget.child,
                  if (widget.enabled && !reducedMotion)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: Listenable.merge([
                            _pressController,
                            if (scope != null) scope.animation,
                          ]),
                          builder: (context, _) {
                            final pressProgress =
                                _usesPress && _pressController.isAnimating
                                ? _pressController.value
                                : null;
                            final idleProgress = scope == null || !_usesIdle
                                ? null
                                : _idleProgress(scope);
                            final progress = pressProgress ?? idleProgress;
                            if (progress == null) {
                              return const SizedBox.shrink();
                            }
                            return CustomPaint(
                              painter: _ShineBandPainter(progress: progress),
                              size: Size.infinite,
                            );
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  double? _idleProgress(_ShineEffectScopeData scope) {
    final cycleMicros =
        widget.interval.inMicroseconds +
        scope.staggerStep.inMicroseconds * (scope.slots - 1);
    if (cycleMicros <= 0) return null;
    final elapsedMicros =
        (scope.animation.value * const Duration(days: 1).inMicroseconds)
            .round();
    final offsetMicros = widget.staggerIndex * scope.staggerStep.inMicroseconds;
    final phaseMicros = (elapsedMicros - offsetMicros) % cycleMicros;
    if (phaseMicros < 0 || phaseMicros >= widget.duration.inMicroseconds) {
      return null;
    }
    return phaseMicros / widget.duration.inMicroseconds;
  }
}

class _ShineBandPainter extends CustomPainter {
  const _ShineBandPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    final bandWidth = size.width * 0.3;
    final left = -bandWidth + (size.width + bandWidth) * progress;
    final rect = Rect.fromLTWH(left, -size.height, bandWidth, size.height * 3);
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0x00FFFFFF), Color(0x4DFFFFFF), Color(0x00FFFFFF)],
        stops: [0, 0.5, 1],
      ).createShader(Rect.fromLTWH(0, 0, bandWidth, size.height * 3));
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-math.pi / 9);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShineBandPainter oldDelegate) =>
      progress != oldDelegate.progress;
}
