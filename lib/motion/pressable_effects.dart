part of '../main.dart';

class EffectButton extends StatelessWidget {
  const EffectButton({
    required this.child,
    this.enabled = true,
    this.color,
    this.glowIntensity = 0.5,
    this.shineMode = ShineTriggerMode.onPress,
    this.glowMode = GlowMode.onPress,
    this.radius = const BorderRadius.all(Radius.circular(AppRadius.medium)),
    this.staggerIndex = 0,
    super.key,
  });

  final Widget child;
  final bool enabled;
  final Color? color;
  final double glowIntensity;
  final ShineTriggerMode shineMode;
  final GlowMode glowMode;
  final BorderRadiusGeometry radius;
  final int staggerIndex;

  @override
  Widget build(BuildContext context) {
    final glowColor = color ?? Theme.of(context).colorScheme.primary;
    return PressableScale(
      child: Listener(
        onPointerDown: enabled ? (_) => HapticFeedback.selectionClick() : null,
        child: GlowEffect(
          color: glowColor,
          intensity: glowIntensity,
          mode: glowMode,
          radius: radius,
          enabled: enabled,
          child: ShineEffect(
            enabled: enabled,
            triggerMode: shineMode,
            radius: radius,
            staggerIndex: staggerIndex,
            child: child,
          ),
        ),
      ),
    );
  }
}

class EffectIcon extends StatelessWidget {
  const EffectIcon({
    required this.icon,
    this.color,
    this.size = AppSize.largeIcon,
    this.glowColor,
    this.glowIntensity = 0.5,
    this.shineMode = ShineTriggerMode.onPress,
    this.glowMode = GlowMode.onPress,
    this.staggerIndex = 0,
    super.key,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final Color? glowColor;
  final double glowIntensity;
  final ShineTriggerMode shineMode;
  final GlowMode glowMode;
  final int staggerIndex;

  @override
  Widget build(BuildContext context) {
    final iconColor = color ?? Theme.of(context).colorScheme.onSurface;
    final effectColor =
        glowColor ?? color ?? Theme.of(context).colorScheme.primary;
    return PressableScale(
      child: Listener(
        onPointerDown: (_) => HapticFeedback.selectionClick(),
        child: GlowEffect(
          color: effectColor,
          intensity: glowIntensity,
          mode: glowMode,
          radius: BorderRadius.circular(size),
          child: ShineEffect(
            triggerMode: shineMode,
            radius: BorderRadius.circular(size),
            staggerIndex: staggerIndex,
            child: Icon(icon, color: iconColor, size: size),
          ),
        ),
      ),
    );
  }
}
