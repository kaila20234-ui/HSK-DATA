part of '../main.dart';

class _EnglishFallbackLocalizationDelegate<T>
    extends LocalizationsDelegate<T> {
  const _EnglishFallbackLocalizationDelegate(this.delegate);

  final LocalizationsDelegate<T> delegate;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<T> load(Locale locale) => delegate.load(const Locale('en'));

  @override
  bool shouldReload(_EnglishFallbackLocalizationDelegate<T> old) => false;
}

class HskDataApp extends StatefulWidget {
  const HskDataApp({
    super.key,
    this.firebaseReady = false,
    this.skipAuthForDev = false,
  });

  final bool firebaseReady;
  final bool skipAuthForDev;

  @override
  State<HskDataApp> createState() => _HskDataAppState();
}

class _HskDataAppState extends State<HskDataApp> {
  late final SettingsStore _settingsStore = SettingsStore(
    inMemory: widget.skipAuthForDev || !widget.firebaseReady,
  );

  @override
  void initState() {
    super.initState();
    _loadThemeMode();
  }

  Future<void> _loadThemeMode() async {
    try {
      final themeMode = await _settingsStore.readThemeMode();
      await _settingsStore.readReduceVisualEffects();
      await _settingsStore.readLanguageCode();
      if (mounted) SettingsStore.themeModeNotifier.value = themeMode;
    } on PlatformException catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'settings',
          context: ErrorDescription('while loading the saved theme mode'),
        ),
      );
    } on MissingPluginException catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'settings',
          context: ErrorDescription('while loading the saved theme mode'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: SettingsStore.themeModeNotifier,
      builder: (context, themeMode, _) =>
          ValueListenableBuilder<Locale>(
        valueListenable: SettingsStore.localeNotifier,
        builder: (context, locale, _) => MaterialApp(
          title: 'HSK-DATA',
          debugShowCheckedModeBanner: false,
          theme: _themeFor(Brightness.light),
          darkTheme: _themeFor(Brightness.dark),
          themeMode: themeMode,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            _EnglishFallbackLocalizationDelegate<MaterialLocalizations>(
              GlobalMaterialLocalizations.delegate,
            ),
            _EnglishFallbackLocalizationDelegate<WidgetsLocalizations>(
              GlobalWidgetsLocalizations.delegate,
            ),
            _EnglishFallbackLocalizationDelegate<CupertinoLocalizations>(
              GlobalCupertinoLocalizations.delegate,
            ),
          ],
          home: widget.skipAuthForDev
              ? const HskDataShell(isPreview: true)
              : AuthGate(firebaseReady: widget.firebaseReady),
        ),
      ),
    );
  }
}

ThemeData _themeFor(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: _green, brightness: brightness)
      .copyWith(
        primary: isDark ? _darkPrimary : _green,
        secondary: isDark ? _darkSecondary : _accent,
        tertiary: _tertiary,
        error: isDark ? _darkError : _error,
        surface: isDark ? _darkSurface : _lightSurface,
        onSurface: isDark ? _darkOnSurface : _ink,
        primaryContainer: isDark ? _darkPrimaryContainer : _mint,
        onPrimaryContainer: isDark ? _darkOnPrimaryContainer : _ink,
      );
  final foreground = scheme.onSurface;
  final muted = isDark ? _darkMuted : _muted;
  final outline = isDark ? _darkOutline : _lightOutline;

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: isDark ? _darkCanvas : _canvas,
    fontFamily: 'Roboto',
    textTheme: TextTheme(
      displaySmall: AppTextStyles.display.copyWith(color: foreground),
      headlineSmall: AppTextStyles.headline.copyWith(color: foreground),
      titleLarge: AppTextStyles.title.copyWith(color: foreground),
      titleMedium: AppTextStyles.titleSmall.copyWith(color: foreground),
      bodyLarge: AppTextStyles.bodyLarge.copyWith(color: foreground),
      bodyMedium: AppTextStyles.body.copyWith(color: foreground),
      bodySmall: AppTextStyles.bodySmall.copyWith(color: muted),
      labelLarge: AppTextStyles.label.copyWith(color: foreground),
      labelMedium: AppTextStyles.labelSmall.copyWith(color: muted),
      labelSmall: AppTextStyles.labelSmall.copyWith(color: muted),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? _darkCanvas : _canvas,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      hintStyle: AppTextStyles.body.copyWith(color: muted),
      labelStyle: TextStyle(color: muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.medium),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.medium),
        borderSide: BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.medium),
        borderSide: BorderSide(
          color: scheme.primary,
          width: AppSize.focusedBorderWidth,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.medium),
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.medium),
        borderSide: BorderSide(
          color: scheme.error,
          width: AppSize.focusedBorderWidth,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.medium),
        side: BorderSide(color: outline),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primary.withValues(alpha: 0.12),
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        return TextStyle(
          fontSize: AppTextStyles.navigationLabel.fontSize,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? scheme.primary : muted,
        );
      }),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
