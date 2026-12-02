import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:hsk_data/main.dart';
import 'package:hsk_data/l10n/generated/app_localizations.dart';

class _EnglishFallbackLocalizationDelegate<T> extends LocalizationsDelegate<T> {
  const _EnglishFallbackLocalizationDelegate(this.delegate);

  final LocalizationsDelegate<T> delegate;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<T> load(Locale locale) => delegate.load(const Locale('en'));

  @override
  bool shouldReload(_EnglishFallbackLocalizationDelegate<T> old) => false;
}

class _UnavailableLocalAuthentication extends LocalAuthentication {
  @override
  Future<bool> get canCheckBiometrics async => false;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => [];
}

class _MemoryPinRepository implements PinRepository {
  String? storedPin;

  @override
  Future<bool> hasPin() async => storedPin != null;

  @override
  Future<void> savePin(String pin) async {
    storedPin = pin;
  }

  @override
  Future<void> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    if (storedPin != currentPin) {
      throw StateError('Current PIN is incorrect.');
    }
    storedPin = newPin;
  }

  @override
  Future<void> clear() async {
    storedPin = null;
  }

  @override
  Future<bool> verifyPin(String pin) async => storedPin == pin;
}

class _CompletingPinRepository extends _MemoryPinRepository {
  final Completer<bool> result = Completer<bool>();

  @override
  Future<bool> verifyPin(String pin) => result.future;
}

class _MemorySupportRepository implements SupportRepository {
  String? submittedCategory;
  String? submittedDescription;
  String? submittedAppVersion;

  @override
  Future<void> submitReport({
    required String category,
    required String description,
    required String appVersion,
  }) async {
    submittedCategory = category;
    submittedDescription = description;
    submittedAppVersion = appVersion;
  }
}

class _MemoryProfileRepository implements ProfileRepository {
  _MemoryProfileRepository(this.profile);

  ProfileDetails profile;

  @override
  Future<ProfileDetails> getProfile() async => profile;

  @override
  Future<ProfileDetails> updateProfile(ProfileDetails details) async {
    profile = details;
    return profile;
  }
}

class _MemoryProfilePhotoRepository implements ProfilePhotoRepository {
  String? photoPath;

  @override
  Future<String?> loadPhotoPath() async => photoPath;

  @override
  Future<String> savePhoto(String sourcePath) async {
    photoPath = sourcePath;
    return sourcePath;
  }

  @override
  Future<void> removePhoto() async {
    photoPath = null;
  }
}

void main() {
  setUp(() async {
    await SettingsStore(inMemory: true).writeReduceVisualEffects(true);
  });

  testWidgets('unconfigured app blocks access to sample payment screens', (
    tester,
  ) async {
    await tester.pumpWidget(const HskDataApp());

    expect(find.text('HSK-DATA is being set up'), findsOneWidget);
    expect(find.text('Required before launch'), findsOneWidget);
    expect(find.text('Firebase project'), findsOneWidget);
    expect(find.text('Airtime and bill provider'), findsOneWidget);
    expect(find.text('Payments and banking partner'), findsOneWidget);
    expect(find.text('Available balance'), findsNothing);
    expect(find.text('DEMO WALLET'), findsNothing);
    expect(find.text('Explore the demo'), findsNothing);
    expect(find.text('₦24,500.00'), findsNothing);
  });

  testWidgets('development auth bypass opens the app shell', (tester) async {
    await tester.pumpWidget(const HskDataApp(skipAuthForDev: true));

    expect(find.text('What do you need today?'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Wallet'), findsOneWidget);
  });

  testWidgets('real authenticated shell is not marked as preview', (
    tester,
  ) async {
    final controller = ProfileController(
      repository: _MemoryProfileRepository(
        const ProfileDetails(fullName: 'Test User'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: HskDataShell(isPreview: false, profileController: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('What do you need today?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saving profile updates the Home greeting immediately', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ProfileController(
      repository: _MemoryProfileRepository(
        const ProfileDetails(fullName: 'Original Name'),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HskDataShell(isPreview: false, profileController: controller),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Personal details'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(find.byType(TextFormField).first, 'Updated Name');
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(find.text('Personal details saved.'), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Hello, Updated Name 👋'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uploaded profile photo appears on Home and Profile larger', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const imagePath = r'C:\test\avatar.png';
    final photoController = ProfilePhotoController(
      repository: _MemoryProfilePhotoRepository(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HskDataShell(
          isPreview: true,
          profilePhotoController: photoController,
          profileController: ProfileController(
            repository: _MemoryProfileRepository(
              const ProfileDetails(fullName: 'Photo Test'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await photoController.savePhoto(imagePath);
    await tester.pump();

    final homeAvatar = tester.widget<CircleAvatar>(
      find.byKey(const ValueKey('home-profile-avatar')),
    );
    expect((homeAvatar.backgroundImage as FileImage).file.path, imagePath);

    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final profileAvatar = tester.widget<CircleAvatar>(
      find.byKey(const ValueKey('profile-avatar-image')),
    );
    expect(profileAvatar.radius, 48);
    expect(find.byKey(const ValueKey(imagePath)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('personal details are editable in development preview mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const HskDataApp(skipAuthForDev: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.ensureVisible(find.text('Personal details'));
    await tester.tap(find.text('Personal details'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Personal details').first, findsOneWidget);
    expect(find.text('Ada Okafor'), findsOneWidget);
    expect(find.text('DEMO-1000000001'), findsOneWidget);
    expect(find.text('Verified phone number'), findsNothing);
    expect(
      find.text('Not collected for a development account'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextFormField).at(1), 'not-an-email');
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Ada Example');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'ada.updated@example.com',
    );
    tester.testTextInput.hide();
    await tester.pump();
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Personal details saved.'), findsOneWidget);
    expect(find.text('Ada Example'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('transaction PIN requires a matching confirmation', (
    tester,
  ) async {
    final repository = _MemoryPinRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: PinSetupScreen(hasExistingPin: false, repository: repository),
      ),
    );

    Future<void> enterDigits(String pin) async {
      for (final digit in pin.split('')) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
    }

    await enterDigits('1234');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await enterDigits('4321');
    await tester.tap(find.text('Confirm PIN'));
    await tester.pumpAndSettle();
    expect(
      find.text('PINs do not match. Create your PIN again.'),
      findsOneWidget,
    );

    await enterDigits('1234');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await enterDigits('1234');
    await tester.tap(find.text('Confirm PIN'));
    await tester.pumpAndSettle();

    expect(find.text('Transaction PIN saved'), findsOneWidget);
    expect(repository.storedPin, '1234');
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing a transaction PIN verifies the current PIN first', (
    tester,
  ) async {
    final repository = _MemoryPinRepository()..storedPin = '1111';
    await tester.pumpWidget(
      MaterialApp(
        home: PinSetupScreen(hasExistingPin: true, repository: repository),
      ),
    );

    Future<void> enterDigits(String pin) async {
      for (final digit in pin.split('')) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
    }

    await enterDigits('2222');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('That PIN does not match. Try again.'), findsOneWidget);

    await enterDigits('1111');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await enterDigits('2222');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await enterDigits('2222');
    await tester.tap(find.text('Confirm PIN'));
    await tester.pumpAndSettle();

    expect(find.text('Transaction PIN saved'), findsOneWidget);
    expect(repository.storedPin, '2222');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'security settings render with preview data and biometric fallback',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SecurityScreen(
            phoneNumber: '+234 801 234 5678',
            pinRepository: _MemoryPinRepository(),
            settingsStore: SettingsStore(inMemory: true),
            localAuthentication: _UnavailableLocalAuthentication(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Biometric unlock'), findsOneWidget);
      expect(find.text('This device'), findsOneWidget);
      expect(find.text('+234 801 234 5678'), findsOneWidget);
      expect(find.text('Lock timeout'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('app lock checks the PIN at launch and after app resume', (
    tester,
  ) async {
    final settings = SettingsStore(inMemory: true);
    await settings.clearAll();
    await settings.writeBiometricEnabled(true);
    await settings.writeLockTimeoutMinutes(0);
    final pins = _MemoryPinRepository()..storedPin = '1234';

    await tester.pumpWidget(
      MaterialApp(
        home: AppLockGate(
          settingsStore: settings,
          pinRepository: pins,
          localAuthentication: _UnavailableLocalAuthentication(),
          child: const Scaffold(body: Text('Private account content')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('HSK-DATA is locked'), findsOneWidget);
    expect(find.text('Private account content'), findsNothing);

    await tester.enterText(find.byType(TextField), '1234');
    await tester.tap(find.text('Unlock with PIN'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Private account content'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('HSK-DATA is locked'), findsOneWidget);
    expect(find.text('Private account content'), findsNothing);

    for (var attempt = 0; attempt < 5; attempt++) {
      await tester.enterText(find.byType(TextField), '0000');
      await tester.tap(find.text('Unlock with PIN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      find.text(
        'Too many incorrect attempts. App unlock is paused for 15 minutes.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('unlock lifecycle does not trigger a second lock', (
    tester,
  ) async {
    final settings = SettingsStore(inMemory: true);
    await settings.clearAll();
    await settings.writeBiometricEnabled(true);
    await settings.writeLockTimeoutMinutes(0);
    final pins = _CompletingPinRepository()..storedPin = '1234';

    await tester.pumpWidget(
      MaterialApp(
        home: AppLockGate(
          settingsStore: settings,
          pinRepository: pins,
          localAuthentication: _UnavailableLocalAuthentication(),
          child: const Scaffold(body: Text('Private account content')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('HSK-DATA is locked'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '1234');
    await tester.tap(find.text('Unlock with PIN'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    pins.result.complete(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Private account content'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Private account content'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sign out clears biometric lock when the account PIN is missing',
    (tester) async {
      final settings = SettingsStore(inMemory: true);
      await settings.clearAll();
      await settings.writeBiometricEnabled(true);
      var signOutCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: AppLockGate(
            settingsStore: settings,
            pinRepository: _MemoryPinRepository(),
            localAuthentication: _UnavailableLocalAuthentication(),
            onSignOut: () async => signOutCalled = true,
            child: const Scaffold(body: Text('Private account content')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('HSK-DATA is locked'), findsOneWidget);
      expect(find.text('Sign out and reset app lock'), findsOneWidget);
      await tester.tap(find.text('Sign out and reset app lock'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(await settings.readBiometricEnabled(), isFalse);
      expect(signOutCalled, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('notification preferences persist in preview memory', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = SettingsStore(inMemory: true);
    await store.clearAll();
    await tester.pumpWidget(
      MaterialApp(home: NotificationsScreen(settingsStore: store)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    var switches = tester.widgetList<SwitchListTile>(
      find.byType(SwitchListTile),
    );
    expect(switches.map((toggle) => toggle.value), [true, false, true, false]);

    await tester.tap(find.text('Promotions'));
    await tester.pump();
    switches = tester.widgetList<SwitchListTile>(find.byType(SwitchListTile));
    expect(switches.elementAt(1).value, isTrue);

    await tester.pumpWidget(
      MaterialApp(home: NotificationsScreen(settingsStore: store)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    switches = tester.widgetList<SwitchListTile>(find.byType(SwitchListTile));
    expect(switches.elementAt(1).value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'emulator explains that device push registration is unavailable',
    (tester) async {
      final store = SettingsStore(inMemory: true);
      await store.clearAll();
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(settingsStore: store, useEmulators: true),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('Enable notifications on this device'));
      await tester.pump();

      expect(
        find.text(
          'Push notifications require a real Firebase project. '
          'You can still test notification preferences in emulator mode.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('language selector changes and persists app locale', (
    tester,
  ) async {
    final store = SettingsStore(inMemory: true);
    await store.clearAll();
    await store.readLanguageCode();
    addTearDown(store.clearAll);

    await tester.pumpWidget(
      ValueListenableBuilder<Locale>(
        valueListenable: SettingsStore.localeNotifier,
        builder: (context, locale, _) => MaterialApp(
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
          home: PreferencesScreen(settingsStore: store, isPreview: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Theme'), findsOneWidget);
    await tester.ensureVisible(find.byType(DropdownButtonFormField<String>));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hausa').last);
    await tester.pumpAndSettle();

    expect(SettingsStore.localeNotifier.value, const Locale('ha'));
    expect(await store.readLanguageCode(), 'ha');
    expect(find.text('Harshe'), findsOneWidget);
  });

  testWidgets('reduce visual effects preference persists and updates live', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = SettingsStore(inMemory: true);
    await store.clearAll();
    await tester.pumpWidget(
      MaterialApp(
        home: PreferencesScreen(settingsStore: store, isPreview: true),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Reduce visual effects'), findsOneWidget);
    expect(SettingsStore.reduceVisualEffectsNotifier.value, isFalse);

    await tester.tap(find.text('Reduce visual effects'));
    await tester.pump();
    expect(await store.readReduceVisualEffects(), isTrue);

    await tester.tap(find.text('Reduce visual effects'));
    await tester.pump();
    expect(await store.readReduceVisualEffects(), isFalse);

    await store.writeReduceVisualEffects(true);
    await store.clearAll();
    expect(SettingsStore.reduceVisualEffectsNotifier.value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preferences apply theme and protect balance in preview mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const HskDataApp(skipAuthForDev: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.ensureVisible(find.text('Preferences'));
    await tester.tap(find.text('Preferences'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Hide balance by default'), findsOneWidget);
    expect(
      find.textContaining('Some translations are machine-translated'),
      findsOneWidget,
    );
    await tester.tap(find.byType(DropdownButtonFormField<ThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    expect(SettingsStore.themeModeNotifier.value, ThemeMode.dark);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );

    await tester.tap(find.text('Hide balance by default'));
    await tester.pump();
    expect(SettingsStore.hideBalanceNotifier.value, isFalse);

    await tester.ensureVisible(find.text('Delete account'));
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(
      find.text('Account deletion is not available. No data was deleted.'),
      findsOneWidget,
    );

    final store = SettingsStore(inMemory: true);
    await store.writeThemeMode(ThemeMode.system);
    await store.writeHideBalanceByDefault(true);
    expect(tester.takeException(), isNull);
  });

  testWidgets('help screen expands FAQs and validates a problem report', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: HelpSupportScreen(versionLoader: () async => '1.0.0+1'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('WhatsApp support'), findsOneWidget);
    expect(find.text(SupportConfig.email), findsOneWidget);
    expect(find.textContaining('+234 901 2892640'), findsOneWidget);
    expect(find.text('1.0.0+1'), findsOneWidget);
    await tester.tap(find.text('Will a payment be made from this app?'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No real airtime or bill payment'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Report a problem'));
    await tester.tap(find.text('Report a problem'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send report'));
    await tester.pump();
    expect(
      find.text('Describe the problem in at least 10 characters.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('support report submits validated details through repository', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _MemorySupportRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: ReportProblemScreen(
          repository: repository,
          appVersion: '1.2.3+4',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextFormField),
      'The service form failed during submission.',
    );
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();

    expect(repository.submittedCategory, 'Service issue');
    expect(
      repository.submittedDescription,
      'The service form failed during submission.',
    );
    expect(repository.submittedAppVersion, '1.2.3+4');
    expect(find.text('Report sent'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('service review remains an explicit non-payment preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const HskDataApp(skipAuthForDev: true));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Airtime').first);
    await tester.pumpAndSettle();
    expect(find.text('Review details'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '08012345678');
    await tester.enterText(find.byType(TextFormField).last, '500');
    await tester.ensureVisible(find.text('Review details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review details'));
    await tester.pumpAndSettle();

    expect(find.text('Review airtime'), findsOneWidget);
    expect(find.text('Preview only. No payment will be made.'), findsOneWidget);
    await tester.ensureVisible(find.text('Continue to preview'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to preview'));
    await tester.pumpAndSettle();

    expect(find.text('Payment preview'), findsOneWidget);
    expect(find.textContaining('no money will be moved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('transfer form has recipient fields and no network selector', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const HskDataApp(skipAuthForDev: true));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Transfer').first);
    await tester.tap(find.text('Transfer').first);
    await tester.pumpAndSettle();

    expect(find.text('Recipient type'), findsOneWidget);
    expect(find.text('HSK-DATA account number'), findsOneWidget);
    expect(find.text('Account name'), findsOneWidget);
    expect(find.text('Name preview will appear here'), findsOneWidget);
    expect(find.text('Note (optional)'), findsOneWidget);
    expect(find.text('Network'), findsNothing);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '1234567890');
    await tester.enterText(fields.at(1), 'For lunch');
    await tester.enterText(fields.at(2), '500');
    await tester.ensureVisible(find.text('Review details'));
    await tester.tap(find.text('Review details'));
    await tester.pumpAndSettle();

    expect(find.text('Review transfer'), findsOneWidget);
    expect(find.text('Recipient type'), findsOneWidget);
    expect(find.text('For lunch'), findsOneWidget);
    expect(find.text('Preview only. No payment will be made.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
