part of '../main.dart';

mixin _ProfileScreen on State<HskDataShell> {
  @override
  HskDataShell get widget;

  ProfileController get _profileController;

  Widget _pageScaffold({
    required String title,
    required String subtitle,
    required Widget child,
  });
  Widget _demoFootnote();

  Widget _profilePage() {
    final displayName = _profileController.profile?.fullName ?? '';
    final accountNumber = widget.accountNumber ?? 'DEMO-1000000001';
    return _pageScaffold(
      title: 'Profile',
      subtitle: 'Your HSK-DATA account details.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.x6),
            child: Column(
              children: [
                ProfileHeader(
                  displayName: displayName,
                  accountNumber: accountNumber,
                  photoRepository: const LocalProfilePhotoRepository(),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.x6),
          _groupLabel('ACCOUNT'),
          _profileOption(
            Icons.person_outline_rounded,
            'Personal details',
            'Manage your account information',
            _openPersonalDetails,
          ),
          _profileOption(
            Icons.lock_outline_rounded,
            'Security',
            'PIN, biometrics and sign-in',
            _openSecurity,
          ),
          _profileOption(
            Icons.notifications_none_rounded,
            'Notifications',
            'Choose what you hear about',
            _openNotifications,
          ),
          const SizedBox(height: AppSpacing.x3),
          _groupLabel('SUPPORT'),
          _profileOption(
            Icons.help_outline_rounded,
            'Help & support',
            'Find answers or get in touch',
            _openHelpSupport,
          ),
          const SizedBox(height: AppSpacing.x3),
          _groupLabel('PREFERENCES'),
          _profileOption(
            Icons.tune_rounded,
            'Preferences',
            'Theme, language and privacy',
            _openPreferences,
          ),
          const SizedBox(height: AppSpacing.x3),
          EffectButton(
            color: Theme.of(context).colorScheme.secondary,
            glowIntensity: 0.25,
            shineMode: ShineTriggerMode.onPress,
            child: OutlinedButton.icon(
              onPressed: _confirmSignOut,
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sign out'),
            ),
          ),
          const SizedBox(height: AppSpacing.x4),
          _demoFootnote(),
        ],
      ),
    );
  }

  Future<void> _openSecurity() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SecurityScreen(
          phoneNumber:
              widget.phoneNumber ??
              (widget.isPreview ? '+234 801 234 5678' : 'Not available'),
          pinRepository: const SecurePinRepository(),
          settingsStore: SettingsStore(inMemory: widget.isPreview),
        ),
      ),
    );
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          settingsStore: SettingsStore(inMemory: widget.isPreview),
        ),
      ),
    );
  }

  Future<void> _openPreferences() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PreferencesScreen(
          settingsStore: SettingsStore(inMemory: widget.isPreview),
          isPreview: widget.isPreview,
        ),
      ),
    );
  }

  Future<void> _openPersonalDetails() async {
    final previewMode = widget.isPreview;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PersonalDetailsScreen(
          controller: _profileController,
          phoneNumber:
              widget.phoneNumber ?? (previewMode ? '+234 801 234 5678' : null),
          accountNumber: widget.accountNumber ?? 'DEMO-1000000001',
          isDevelopmentAccount:
              previewMode ||
              (useFirebaseEmulators &&
                  FirebaseAuth.instance.currentUser?.phoneNumber == null),
        ),
      ),
    );
    if (!mounted || saved != true) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.white),
              SizedBox(width: AppSpacing.x2),
              Expanded(child: Text('Personal details saved.')),
            ],
          ),
        ),
      );
  }

  Future<void> _openHelpSupport() {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const HelpSupportScreen()),
    );
  }

  Widget _groupLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.x2,
        bottom: AppSpacing.x1,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _profileOption(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: PressableScale(
        child: GlowEffect(
          color: scheme.primary,
          intensity: 0.16,
          mode: GlowMode.onPress,
          radius: BorderRadius.circular(AppRadius.medium),
          child: ListTile(
            minLeadingWidth: 48,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.x2,
              vertical: AppSpacing.x1,
            ),
            leading: CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              child: Icon(
                icon,
                color: scheme.primary,
                size: AppSize.mediumIcon,
              ),
            ),
            title: Text(title, style: Theme.of(context).textTheme.titleMedium),
            subtitle: Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
            onTap: onTap,
          ),
        ),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout_rounded),
        title: const Text('Sign out?'),
        content: const Text(
          'You can sign back in with your verified phone number.',
        ),
        actions: [
          EffectButton(
            color: Theme.of(dialogContext).colorScheme.secondary,
            glowIntensity: 0.16,
            shineMode: ShineTriggerMode.onPress,
            child: TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
          ),
          EffectButton(
            color: Theme.of(dialogContext).colorScheme.secondary,
            glowIntensity: 0.25,
            shineMode: ShineTriggerMode.onPress,
            child: FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Sign out'),
            ),
          ),
        ],
      ),
    );
    if (shouldSignOut != true || !mounted) return;
    if (Firebase.apps.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preview mode has no signed-in account.')),
      );
      return;
    }
    try {
      await FirebaseAuth.instance.signOut();
      _profileController.clear();
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).colorScheme.error,
          content: Text(error.message ?? 'Could not sign out.'),
        ),
      );
    }
  }
}
