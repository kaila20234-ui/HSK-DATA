part of '../../main.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    required this.settingsStore,
    this.useEmulators = useFirebaseEmulators,
    super.key,
  });

  final SettingsStore settingsStore;
  final bool useEmulators;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _notificationRows = <_NotificationSetting>[
    _NotificationSetting(
      key: 'transactions',
      title: 'Transactions',
      detail: 'Updates about wallet activity and transfers.',
      icon: Icons.receipt_long_rounded,
    ),
    _NotificationSetting(
      key: 'promotions',
      title: 'Promotions',
      detail: 'Offers and announcements from HSK-DATA.',
      icon: Icons.local_offer_outlined,
    ),
    _NotificationSetting(
      key: 'security_alerts',
      title: 'Security alerts',
      detail: 'Sign-in and important account security events.',
      icon: Icons.shield_outlined,
    ),
    _NotificationSetting(
      key: 'product_updates',
      title: 'Product updates',
      detail: 'New features and service availability changes.',
      icon: Icons.campaign_outlined,
    ),
  ];

  Map<String, bool> _preferences = const {};
  bool _loading = true;
  bool _registeringDevice = false;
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
      final preferences = await widget.settingsStore
          .readNotificationPreferences();
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        _loading = false;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.message ?? 'Notification settings are unavailable.';
        _loading = false;
      });
    } on MissingPluginException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Notification settings are unavailable: ${error.message}';
        _loading = false;
      });
    }
  }

  Future<void> _setPreference(String key, bool value) async {
    final previous = _preferences[key] ?? false;
    setState(() => _preferences = {..._preferences, key: value});
    try {
      await widget.settingsStore.writeNotificationPreference(key, value);
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() => _preferences = {..._preferences, key: previous});
      _showError(error.message ?? 'Could not save notification preference.');
    } on MissingPluginException catch (error) {
      if (!mounted) return;
      setState(() => _preferences = {..._preferences, key: previous});
      _showError('Could not save notification preference: ${error.message}');
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      setState(() => _preferences = {..._preferences, key: previous});
      _showError(error.message ?? 'Could not save notification preference.');
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() => _preferences = {..._preferences, key: previous});
      _showError(error.message ?? 'Could not save notification preference.');
    }
  }

  Future<void> _enablePushNotifications() async {
    if (widget.useEmulators) {
      _showMessage(
        'Push notifications require a real Firebase project. '
        'You can still test notification preferences in emulator mode.',
      );
      return;
    }

    setState(() => _registeringDevice = true);
    try {
      final registered = await PushNotificationRepository()
          .requestPermissionAndRegister();
      if (!mounted) return;
      _showMessage(
        registered
            ? 'This device is registered for notifications.'
            : 'Notifications were not enabled on this device.',
      );
    } on FirebaseFunctionsException catch (error) {
      if (mounted) _showError(error.message ?? 'Could not register this device.');
    } on FirebaseException catch (error) {
      if (mounted) _showError(error.message ?? 'Could not enable notifications.');
    } on PlatformException catch (error) {
      if (mounted) _showError(error.message ?? 'Could not enable notifications.');
    } finally {
      if (mounted) setState(() => _registeringDevice = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).colorScheme.error,
          content: Text(message),
        ),
      );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _loadingState() {
    return const Column(
      children: [
        ShimmerBox(width: double.infinity, height: 82),
        SizedBox(height: AppSpacing.x3),
        ShimmerBox(width: double.infinity, height: 82),
        SizedBox(height: AppSpacing.x3),
        ShimmerBox(width: double.infinity, height: 82),
        SizedBox(height: AppSpacing.x3),
        ShimmerBox(width: double.infinity, height: 82),
      ],
    );
  }

  Widget _errorState() {
    return AppCard(
      child: Column(
        children: [
          Icon(
            Icons.notifications_off_outlined,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: AppSpacing.x2),
          Text(
            _loadError ?? 'Notification settings could not be loaded.',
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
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
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Choose which updates you would like to receive.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.x4),
                        OutlinedButton.icon(
                          onPressed: _registeringDevice
                              ? null
                              : _enablePushNotifications,
                          icon: _registeringDevice
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.notifications_active_outlined),
                          label: Text(
                            _registeringDevice
                                ? 'Registering device…'
                                : 'Enable notifications on this device',
                          ),
                        ),
                        const SizedBox(height: AppSpacing.x3),
                        ..._notificationRows.asMap().entries.map((entry) {
                          final index = entry.key;
                          final setting = entry.value;
                          return Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.x3,
                            ),
                            child: AnimatedEntry(
                              delay: Duration(milliseconds: 50 * index),
                              child: AppCard(
                                padding: EdgeInsets.zero,
                                child: GlowEffect(
                                  color: Theme.of(context).colorScheme.primary,
                                  intensity: 0.14,
                                  mode: GlowMode.onPress,
                                  radius: BorderRadius.circular(
                                    AppRadius.medium,
                                  ),
                                  child: SwitchListTile.adaptive(
                                    minVerticalPadding: AppSpacing.x2,
                                    secondary: Icon(
                                      setting.icon,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                    title: Text(setting.title),
                                    subtitle: Text(setting.detail),
                                    value: _preferences[setting.key] ?? false,
                                    onChanged: (value) =>
                                        _setPreference(setting.key, value),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationSetting {
  const _NotificationSetting({
    required this.key,
    required this.title,
    required this.detail,
    required this.icon,
  });

  final String key;
  final String title;
  final String detail;
  final IconData icon;
}
