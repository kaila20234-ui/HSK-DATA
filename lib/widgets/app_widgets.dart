part of '../main.dart';

class ServiceTile extends StatelessWidget {
  const ServiceTile({
    super.key,
    required this.name,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String name;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: EffectButton(
        color: color,
        glowIntensity: 0.32,
        shineMode: ShineTriggerMode.onPress,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.x2,
              vertical: AppSpacing.x3,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: AppSize.serviceIcon,
                  height: AppSize.serviceIcon,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                  child: GlowEffect(
                    color: color,
                    intensity: 0.35,
                    mode: GlowMode.selected,
                    radius: BorderRadius.circular(AppRadius.small),
                    child: Icon(icon, color: color, size: AppSize.largeIcon),
                  ),
                ),
                const SizedBox(height: AppSpacing.x2),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TransactionItem {
  const TransactionItem({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.icon,
    required this.color,
    required this.status,
    this.incoming = false,
    this.reference,
    this.failureReason,
    this.providerToken,
    this.providerUnits,
    this.isPreview = true,
  });

  final String title;
  final String subtitle;
  final String amount;
  final IconData icon;
  final Color color;
  final String status;
  final bool incoming;
  final String? reference;
  final String? failureReason;
  final String? providerToken;
  final String? providerUnits;
  final bool isPreview;
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.action,
    this.onAction,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (action != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: _green,
            ),
            child: Text(action!),
          ),
      ],
    );
  }
}

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.onTap,
  });

  final TransactionItem transaction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusColor = switch (transaction.status.toLowerCase()) {
      'pending' || 'processing' => _warning,
      'failed' => scheme.error,
      'under review' || 'reversed' => scheme.tertiary,
      _ => _success,
    };
    final statusIcon = switch (transaction.status.toLowerCase()) {
      'pending' || 'processing' => Icons.schedule_rounded,
      'failed' => Icons.error_outline_rounded,
      'under review' => Icons.manage_search_rounded,
      'reversed' => Icons.undo_rounded,
      _ => Icons.check_circle_outline_rounded,
    };
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.medium),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.x3),
          child: Row(
            children: [
              Container(
                width: AppSize.transactionIcon,
                height: AppSize.transactionIcon,
                decoration: BoxDecoration(
                  color: transaction.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: Icon(
                  transaction.icon,
                  color: transaction.color,
                  size: AppSize.mediumIcon,
                ),
              ),
              const SizedBox(width: AppSpacing.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transaction.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.x1),
                    Text(
                      transaction.subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    transaction.amount,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: transaction.incoming ? _success : scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x1),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.x2,
                        vertical: AppSpacing.x1,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            statusIcon,
                            size: AppSize.statusIcon,
                            color: statusColor,
                          ),
                          const SizedBox(width: AppSpacing.x1),
                          Text(
                            transaction.status,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: statusColor,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BalanceCard extends StatelessWidget {
  const BalanceCard({
    super.key,
    required this.balanceVisible,
    required this.onVisibilityChanged,
    required this.onAddMoney,
    required this.onSendMoney,
    required this.balanceKobo,
    required this.isPreview,
    this.addMoneyLabel = 'Add money',
    this.sendMoneyLabel = 'Send money',
  });

  final bool balanceVisible;
  final ValueChanged<bool> onVisibilityChanged;
  final VoidCallback onAddMoney;
  final VoidCallback onSendMoney;
  final int balanceKobo;
  final bool isPreview;
  final String addMoneyLabel;
  final String sendMoneyLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_walletGradientStart, _walletGradientEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.large),
        boxShadow: [
          BoxShadow(
            color: _green.withValues(alpha: 0.18),
            blurRadius: AppSize.balanceCardShadowBlur,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -54,
            child: _decorativeCircle(
              AppSize.balanceDecoration,
              _walletForeground.withValues(alpha: 0.06),
            ),
          ),
          Positioned(
            right: 44,
            bottom: -92,
            child: _decorativeCircle(
              AppSize.balanceDecoration,
              _walletForeground.withValues(alpha: 0.05),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.x6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: _walletMutedForeground,
                      size: AppSize.mediumIcon,
                    ),
                    const SizedBox(width: AppSpacing.x2),
                    Expanded(
                      child: Text(
                        'Available balance',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _walletMutedForeground),
                      ),
                    ),
                    GlowEffect(
                      color: Theme.of(context).colorScheme.primary,
                      intensity: 0.16,
                      mode: GlowMode.onPress,
                      radius: BorderRadius.circular(AppRadius.pill),
                      child: IconButton(
                        onPressed: () => onVisibilityChanged(!balanceVisible),
                        tooltip: balanceVisible
                            ? 'Hide balance'
                            : 'Show balance',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: AppSize.touchTarget,
                          minHeight: AppSize.touchTarget,
                        ),
                        iconSize: AppSize.mediumIcon,
                        color: _walletForeground,
                        icon: Icon(
                          balanceVisible
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.x1),
                AnimatedSwitcher(
                  duration: AppMotion.duration(
                    context,
                    const Duration(milliseconds: 240),
                  ),
                  child: balanceVisible
                      ? TweenAnimationBuilder<double>(
                          key: const ValueKey('visible-balance'),
                          tween: Tween(begin: 0, end: balanceKobo / 100),
                          duration: AppMotion.duration(
                            context,
                            const Duration(milliseconds: 700),
                          ),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) => Text(
                            '₦${_formatNaira(value)}',
                            style: AppTextStyles.balance,
                          ),
                        )
                      : const Text(
                          '₦ ••••••',
                          key: ValueKey('hidden-balance'),
                          style: AppTextStyles.balance,
                        ),
                ),
                const SizedBox(height: AppSpacing.x1),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.x2,
                    vertical: AppSpacing.x1,
                  ),
                  decoration: BoxDecoration(
                    color: _walletForeground.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    isPreview ? 'DEMO WALLET' : 'NGN WALLET',
                    style: AppTextStyles.labelSmall.copyWith(
                      color: _walletForeground,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.x4),
                Row(
                  children: [
                    Expanded(
                      child: _walletAction(
                        context: context,
                        icon: Icons.add_rounded,
                        label: addMoneyLabel,
                        onTap: onAddMoney,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.x2),
                    Expanded(
                      child: _walletAction(
                        context: context,
                        icon: Icons.arrow_upward_rounded,
                        label: sendMoneyLabel,
                        onTap: onSendMoney,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _decorativeCircle(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );

  Widget _walletAction({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final isPrimaryAction = label == 'Fund' || label == 'Withdraw';
    return Material(
      color: _walletForeground.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: EffectButton(
        color: Theme.of(context).colorScheme.secondary,
        glowIntensity: isPrimaryAction ? 0.45 : 0.3,
        shineMode: isPrimaryAction
            ? ShineTriggerMode.idle
            : ShineTriggerMode.onPress,
        staggerIndex: label == 'Withdraw' ? 1 : 0,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.x3,
              horizontal: AppSpacing.x3,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: AppSize.smallIcon, color: _walletForeground),
                const SizedBox(width: AppSpacing.x2),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.labelSmall.copyWith(
                      color: _walletForeground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.x4),
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: Padding(padding: padding, child: child),
    );
  }
}

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.staggerIndex = 0,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final int staggerIndex;

  @override
  Widget build(BuildContext context) {
    final callback = isLoading ? null : onPressed;
    return EffectButton(
      enabled: callback != null,
      glowIntensity: 0.45,
      shineMode: ShineTriggerMode.idle,
      glowMode: GlowMode.onPress,
      staggerIndex: staggerIndex,
      child: FilledButton(
        onPressed: callback,
        child: isLoading
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      ),
    );
  }
}

class AnimatedEntry extends StatelessWidget {
  const AnimatedEntry({
    required this.child,
    this.delay = Duration.zero,
    super.key,
  });

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final animationDuration = const Duration(milliseconds: 260);
    final totalDuration = reducedMotion
        ? Duration.zero
        : delay + animationDuration;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reducedMotion ? 1 : 0, end: 1),
      duration: totalDuration,
      curve: Curves.linear,
      builder: (context, value, child) {
        final progress = reducedMotion
            ? 1.0
            : ((value * totalDuration.inMilliseconds - delay.inMilliseconds) /
                      animationDuration.inMilliseconds)
                  .clamp(0.0, 1.0);
        final eased = Curves.easeOutCubic.transform(progress);
        return Opacity(
          opacity: eased,
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - eased)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class PressableScale extends StatefulWidget {
  const PressableScale({required this.child, super.key});

  final Widget child;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed && !MediaQuery.disableAnimationsOf(context) ? 0.97 : 1,
        duration: AppMotion.duration(
          context,
          const Duration(milliseconds: 140),
        ),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

String _formatNaira(double value) {
  final whole = value.floor();
  final groupedWhole = whole.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final cents = ((value - whole) * 100).round().toString().padLeft(2, '0');
  return '$groupedWhole.$cents';
}

class ShimmerBox extends StatefulWidget {
  const ShimmerBox({required this.width, required this.height, super.key});

  final double width;
  final double height;

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final shift = reducedMotion ? 0.0 : _controller.value * 2.4 - 1.2;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.small),
            gradient: LinearGradient(
              begin: Alignment(shift - 1, 0),
              end: Alignment(shift + 1, 0),
              colors: [
                scheme.surfaceContainerHighest,
                scheme.surface,
                scheme.surfaceContainerHighest,
              ],
            ),
          ),
        );
      },
    );
  }
}
