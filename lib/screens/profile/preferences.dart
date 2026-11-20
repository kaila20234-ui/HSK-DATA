part of '../../main.dart';

class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({
    required this.settingsStore,
    required this.isPreview,
    super.key,
  });

  final SettingsStore settingsStore;
  final bool isPreview;

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  bool _loading = true;
  bool _hideBalance = true;
  bool _reduceVisualEffects = false;
  bool _savingHideBalance = false;
  bool _savingReduceVisualEffects = false;
  ThemeMode _themeMode = ThemeMode.system;
  String _languageCode = 'en';
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final values = await Future.wait<Object>([
        widget.settingsStore.readThemeMode(),
        widget.settingsStore.readLanguageCode(),
        widget.settingsStore.readHideBalanceByDefault(),
        widget.settingsStore.readReduceVisualEffects(),
      ]);
      if (!mounted) return;
      setState(() {
        _themeMode = values[0] as ThemeMode;
        _languageCode = values[1] as String;
        _hideBalance = values[2] as bool;
        _reduceVisualEffects = values[3] as bool;
        _loading = false;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError =
            error.message ?? _appL10n(context).couldNotLoadPreferences;
        _loading = false;
      });
    } on MissingPluginException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError =
            '${_appL10n(context).couldNotLoadPreferences} ${error.message}';
        _loading = false;
      });
    }
  }

  Future<void> _setThemeMode(ThemeMode? mode) async {
    if (mode == null) return;
    final previous = _themeMode;
    setState(() => _themeMode = mode);
    try {
      await widget.settingsStore.writeThemeMode(mode);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _themeMode = previous);
      _showError(error.message ?? 'Could not save the theme preference.');
    } on MissingPluginException catch (error) {
      if (mounted) setState(() => _themeMode = previous);
      _showError('Could not save the theme preference: ${error.message}');
    }
  }

  Future<void> _setLanguage(String? language) async {
    if (language == null || language == _languageCode) return;
    final previous = _languageCode;
    final l10n = _appL10n(context);
    try {
      await widget.settingsStore.writeLanguageCode(language);
      if (mounted) setState(() => _languageCode = language);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _languageCode = previous);
      _showError(error.message ?? l10n.couldNotSaveLanguage);
    } on StateError catch (error) {
      if (mounted) setState(() => _languageCode = previous);
      _showError(error.message);
    } on MissingPluginException catch (error) {
      if (mounted) setState(() => _languageCode = previous);
      _showError('${l10n.couldNotSaveLanguage} ${error.message}');
    }
  }

  Future<void> _setHideBalance(bool hide) async {
    final previous = _hideBalance;
    setState(() {
      _hideBalance = hide;
      _savingHideBalance = true;
    });
    try {
      await widget.settingsStore.writeHideBalanceByDefault(hide);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _hideBalance = previous);
      _showError(error.message ?? 'Could not save the balance preference.');
    } on MissingPluginException catch (error) {
      if (mounted) setState(() => _hideBalance = previous);
      _showError('Could not save the balance preference: ${error.message}');
    } finally {
      if (mounted) setState(() => _savingHideBalance = false);
    }
  }

  Future<void> _setReduceVisualEffects(bool reduce) async {
    final previous = _reduceVisualEffects;
    setState(() {
      _reduceVisualEffects = reduce;
      _savingReduceVisualEffects = true;
    });
    try {
      await widget.settingsStore.writeReduceVisualEffects(reduce);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _reduceVisualEffects = previous);
      _showError(
        error.message ?? 'Could not save the visual effects preference.',
      );
    } on MissingPluginException catch (error) {
      if (mounted) setState(() => _reduceVisualEffects = previous);
      _showError(
        'Could not save the visual effects preference: ${error.message}',
      );
    } finally {
      if (mounted) setState(() => _savingReduceVisualEffects = false);
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final firstConfirmation = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(
          Icons.delete_outline_rounded,
          color: Theme.of(context).colorScheme.error,
        ),
        title: const Text('Delete account?'),
        content: const Text(
          'This will remove your profile data and sign you out. Any account '
          'number reservation will be retired without keeping personal data.',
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
            color: Theme.of(dialogContext).colorScheme.error,
            glowIntensity: 0.3,
            shineMode: ShineTriggerMode.onPress,
            child: FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Continue'),
            ),
          ),
        ],
      ),
    );
    if (firstConfirmation != true || !mounted) return;

    final finalConfirmation = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm deletion request'),
        content: const Text(
          'This action is final. Your account and profile will be deleted from '
          'the verified backend, and you will be signed out.',
        ),
        actions: [
          EffectButton(
            color: Theme.of(dialogContext).colorScheme.secondary,
            glowIntensity: 0.16,
            shineMode: ShineTriggerMode.onPress,
            child: TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Go back'),
            ),
          ),
          EffectButton(
            color: Theme.of(dialogContext).colorScheme.error,
            glowIntensity: 0.35,
            shineMode: ShineTriggerMode.onPress,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Confirm'),
            ),
          ),
        ],
      ),
    );
    if (finalConfirmation == true && mounted) {
      await _requestAccountDeletion();
    }
  }

  void _showMessageForMessenger(
    ScaffoldMessengerState messenger,
    String message,
  ) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  void _showErrorForMessenger(
    ScaffoldMessengerState messenger,
    String message,
  ) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: Theme.of(context).colorScheme.error,
        content: Text(message),
      ),
    );
  }

  Future<void> _requestAccountDeletion() async {
    if (widget.isPreview) {
      _showMessage('Account deletion is not available. No data was deleted.');
      return;
    }

    if (Firebase.apps.isEmpty) {
      try {
        await const LocalProfilePhotoRepository().removePhoto();
      } catch (_) {}
      try {
        await const SecurePinRepository().clear();
      } catch (_) {}
      try {
        await SettingsStore().clearAll();
      } catch (_) {}
      _showMessage('Account deletion is not available. No data was deleted.');
      return;
    }

    try {
      final callable = FirebaseFunctions.instance.httpsCallable(
        'deleteAccount',
      );
      final result = await callable.call();
      final deleted =
          result.data is Map && (result.data as Map)['deleted'] == true;
      if (!mounted) return;
      if (deleted) {
        try {
          await const LocalProfilePhotoRepository().removePhoto();
        } catch (_) {}
        try {
          await const SecurePinRepository().clear();
        } catch (_) {}
        try {
          await SettingsStore().clearAll();
        } catch (_) {}
        await signOutWithNotificationCleanup();
        _showMessage('Your account has been deleted.');
      }
    } on FirebaseFunctionsException catch (error) {
      _showError(error.message ?? 'Account deletion could not be completed.');
    } on FirebaseAuthException catch (error) {
      _showError(error.message ?? 'Could not finish account deletion.');
    } catch (error) {
      _showError('Account deletion could not be completed.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    _showErrorForMessenger(messenger, message);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    _showMessageForMessenger(messenger, message);
  }

  String _themeLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'System',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
  };

  Widget _loadingState() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShimmerBox(width: double.infinity, height: 78),
        SizedBox(height: AppSpacing.x3),
        ShimmerBox(width: double.infinity, height: 78),
        SizedBox(height: AppSpacing.x3),
        ShimmerBox(width: double.infinity, height: 78),
      ],
    );
  }

  Widget _errorState() {
    return AppCard(
      child: Column(
        children: [
          Icon(
            Icons.settings_outlined,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: AppSpacing.x2),
          Text(
            _loadError ?? 'Preferences could not be loaded.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.x3),
          OutlinedButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _preferences() {
    final scheme = Theme.of(context).colorScheme;
    final l10n = _appL10n(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _groupHeading(context, l10n.appearanceSection),
        AppCard(
          child: DropdownButtonFormField<ThemeMode>(
            initialValue: _themeMode,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.theme,
              prefixIcon: const Icon(Icons.brightness_6_outlined),
            ),
            items: ThemeMode.values
                .map(
                  (mode) => DropdownMenuItem(
                    value: mode,
                    child: Text(_themeLabel(mode)),
                  ),
                )
                .toList(),
            onChanged: _setThemeMode,
          ),
        ),
        const SizedBox(height: AppSpacing.x4),
        AppCard(
          child: DropdownButtonFormField<String>(
            initialValue: _languageCode,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.language,
              prefixIcon: const Icon(Icons.language_rounded),
            ),
            items: [
              DropdownMenuItem(
                value: 'en',
                    child: Text(l10n.englishLanguage),
              ),
              DropdownMenuItem(
                value: 'ha',
                child: Text(l10n.hausaLanguage),
              ),
              DropdownMenuItem(
                value: 'yo',
                child: Text(l10n.yorubaLanguage),
              ),
              DropdownMenuItem(
                value: 'ig',
                child: Text(l10n.igboLanguage),
              ),
            ],
            onChanged: _setLanguage,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x2,
            AppSpacing.x1,
            AppSpacing.x2,
            0,
          ),
          child: Text(
            l10n.languageReviewNotice,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
        _groupHeading(context, l10n.privacySection),
        AppCard(
          padding: EdgeInsets.zero,
          child: GlowEffect(
            color: scheme.primary,
            intensity: 0.14,
            mode: GlowMode.onPress,
            radius: BorderRadius.circular(AppRadius.medium),
            child: SwitchListTile.adaptive(
              minVerticalPadding: AppSpacing.x2,
              secondary: Icon(
                Icons.visibility_off_outlined,
                color: scheme.primary,
              ),
              title: Text(l10n.hideBalance),
              subtitle: const Text(
                'Hide your balance when opening Home and Wallet',
              ),
              value: _hideBalance,
              onChanged: _savingHideBalance ? null : _setHideBalance,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
        _groupHeading(context, 'ACCESSIBILITY'),
        AppCard(
          padding: EdgeInsets.zero,
          child: GlowEffect(
            color: scheme.primary,
            intensity: 0.14,
            mode: GlowMode.onPress,
            radius: BorderRadius.circular(AppRadius.medium),
            child: SwitchListTile.adaptive(
              minVerticalPadding: AppSpacing.x2,
              secondary: Icon(
                Icons.motion_photos_off_rounded,
                color: scheme.primary,
              ),
              title: Text(l10n.reduceVisualEffects),
              subtitle: const Text(
                'Disable shine and glow animations throughout the app',
              ),
              value: _reduceVisualEffects,
              onChanged: _savingReduceVisualEffects
                  ? null
                  : _setReduceVisualEffects,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
        _groupHeading(context, 'ACCOUNT'),
        GlowEffect(
          color: scheme.error,
          intensity: 0.22,
          mode: GlowMode.onPress,
          radius: BorderRadius.circular(AppRadius.medium),
          child: OutlinedButton.icon(
            onPressed: _confirmDeleteAccount,
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete account'),
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.error,
              minimumSize: const Size.fromHeight(AppSize.touchTarget),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x2),
        Text(
          widget.isPreview
              ? 'Preview mode: no account deletion request will be sent.'
              : 'Account deletion is not available in this version.',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Preferences')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSize.contentMaxWidth,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.x4),
              child: _loading
                  ? _loadingState()
                  : _loadError != null
                  ? _errorState()
                  : _preferences(),
            ),
          ),
        ),
      ),
    );
  }
}
