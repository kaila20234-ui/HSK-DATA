part of '../main.dart';

class SettingsStore {
  SettingsStore({this.inMemory = false});

  static const _biometricKey = 'security.biometric_enabled';
  static const _lockTimeoutKey = 'security.lock_timeout_minutes';
  static const _themeKey = 'preferences.theme_mode';
  static const _languageKey = 'preferences.language';
  static const _hideBalanceKey = 'preferences.hide_balance_by_default';
  static const _reduceVisualEffectsKey = 'preferences.reduce_visual_effects';
  static const _notificationPrefix = 'notifications.';
  static const _notificationDefaults = <String, bool>{
    'transactions': true,
    'promotions': false,
    'security_alerts': true,
    'product_updates': false,
  };
  static const _supportedLanguageCodes = {'en', 'ha', 'yo', 'ig'};
  static final Map<String, Object> _previewSettings = {};
  static final ValueNotifier<ThemeMode> themeModeNotifier = ValueNotifier(
    ThemeMode.system,
  );
  static final ValueNotifier<bool> hideBalanceNotifier = ValueNotifier(true);
  static final ValueNotifier<bool> reduceVisualEffectsNotifier = ValueNotifier(
    false,
  );
  static final ValueNotifier<Locale> localeNotifier = ValueNotifier(
    const Locale('en'),
  );

  final bool inMemory;

  Future<ThemeMode> readThemeMode() async {
    final stored = inMemory
        ? _previewSettings[_themeKey] as String?
        : (await SharedPreferences.getInstance()).getString(_themeKey);
    final mode = switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    themeModeNotifier.value = mode;
    return mode;
  }

  Future<void> writeThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
    };
    if (inMemory) {
      _previewSettings[_themeKey] = value;
    } else {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_themeKey, value);
    }
    themeModeNotifier.value = mode;
  }

  Future<String> readLanguageCode() async {
    final language = inMemory
        ? _previewSettings[_languageKey] as String?
        : (await SharedPreferences.getInstance()).getString(_languageKey);
    final code = _supportedLanguageCodes.contains(language) ? language! : 'en';
    localeNotifier.value = Locale(code);
    return code;
  }

  Future<void> writeLanguageCode(String language) async {
    if (!_supportedLanguageCodes.contains(language)) {
      throw ArgumentError.value(
        language,
        'language',
        'Unsupported language code.',
      );
    }
    if (inMemory) {
      _previewSettings[_languageKey] = language;
      localeNotifier.value = Locale(language);
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(_languageKey, language);
    if (!saved) throw StateError('Could not save the language preference.');
    localeNotifier.value = Locale(language);
  }

  Future<bool> readHideBalanceByDefault() async {
    final hide = inMemory
        ? _previewSettings[_hideBalanceKey] as bool? ?? true
        : (await SharedPreferences.getInstance()).getBool(_hideBalanceKey) ??
              true;
    hideBalanceNotifier.value = hide;
    return hide;
  }

  Future<void> writeHideBalanceByDefault(bool hide) async {
    if (inMemory) {
      _previewSettings[_hideBalanceKey] = hide;
    } else {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_hideBalanceKey, hide);
    }
    hideBalanceNotifier.value = hide;
  }

  Future<bool> readReduceVisualEffects() async {
    final reduce = inMemory
        ? _previewSettings[_reduceVisualEffectsKey] as bool? ?? false
        : (await SharedPreferences.getInstance()).getBool(
                _reduceVisualEffectsKey,
              ) ??
              false;
    reduceVisualEffectsNotifier.value = reduce;
    return reduce;
  }

  Future<void> writeReduceVisualEffects(bool reduce) async {
    if (inMemory) {
      _previewSettings[_reduceVisualEffectsKey] = reduce;
    } else {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_reduceVisualEffectsKey, reduce);
    }
    reduceVisualEffectsNotifier.value = reduce;
  }

  Future<bool> readBiometricEnabled() async {
    if (inMemory) return _previewSettings[_biometricKey] as bool? ?? false;
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_biometricKey) ?? false;
  }

  Future<void> writeBiometricEnabled(bool enabled) async {
    if (inMemory) {
      _previewSettings[_biometricKey] = enabled;
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setBool(_biometricKey, enabled);
    if (!saved) {
      throw StateError('Could not save the biometric unlock setting.');
    }
  }

  Future<int> readLockTimeoutMinutes() async {
    if (inMemory) return _previewSettings[_lockTimeoutKey] as int? ?? 1;
    final preferences = await SharedPreferences.getInstance();
    return preferences.getInt(_lockTimeoutKey) ?? 1;
  }

  Future<void> writeLockTimeoutMinutes(int minutes) async {
    if (![0, 1, 5].contains(minutes)) {
      throw ArgumentError.value(
        minutes,
        'minutes',
        'Unsupported lock timeout.',
      );
    }
    if (inMemory) {
      _previewSettings[_lockTimeoutKey] = minutes;
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(_lockTimeoutKey, minutes);
  }

  Future<Map<String, bool>> readNotificationPreferences() async {
    if (inMemory) {
      return {
        for (final entry in _notificationDefaults.entries)
          entry.key: _previewSettings[_notificationPrefix + entry.key] is bool
              ? _previewSettings[_notificationPrefix + entry.key] as bool
              : entry.value,
      };
    }
    final preferences = await SharedPreferences.getInstance();
    return {
      for (final entry in _notificationDefaults.entries)
        entry.key:
            preferences.getBool(_notificationPrefix + entry.key) ?? entry.value,
    };
  }

  Future<void> writeNotificationPreference(String key, bool enabled) async {
    if (!_notificationDefaults.containsKey(key)) {
      throw ArgumentError.value(key, 'key', 'Unknown notification preference.');
    }
    final storageKey = _notificationPrefix + key;
    if (inMemory) {
      _previewSettings[storageKey] = enabled;
      return;
    }
    if (Firebase.apps.isNotEmpty) {
      await PushNotificationRepository().writePreference(key, enabled);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(storageKey, enabled);
  }

  Future<void> clearAll() async {
    if (inMemory) {
      _previewSettings.clear();
      reduceVisualEffectsNotifier.value = false;
      localeNotifier.value = const Locale('en');
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.clear();
    reduceVisualEffectsNotifier.value = false;
    localeNotifier.value = const Locale('en');
  }
}
