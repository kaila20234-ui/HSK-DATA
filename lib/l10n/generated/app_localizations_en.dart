// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get homeTab => 'Home';

  @override
  String get activityTab => 'Activity';

  @override
  String get walletTab => 'Wallet';

  @override
  String get profileTab => 'Profile';

  @override
  String get goodMorning => 'Good morning';

  @override
  String get goodAfternoon => 'Good afternoon';

  @override
  String get goodEvening => 'Good evening';

  @override
  String helloUser(String name) {
    return 'Hello, $name 👋';
  }

  @override
  String get quickActions => 'Quick actions';

  @override
  String get whatNeedToday => 'What do you need today?';

  @override
  String get recentActivity => 'Recent activity';

  @override
  String get seeAll => 'See all';

  @override
  String get walletTitle => 'Your wallet';

  @override
  String get walletSubtitle => 'A simple overview of your wallet.';

  @override
  String get moneyIn => 'Money in';

  @override
  String get moneyOut => 'Money out';

  @override
  String get noTransactions => 'No transactions yet.';

  @override
  String get activityTitle => 'Activity';

  @override
  String get activitySubtitle => 'Your money movement, all in one place.';

  @override
  String get filterAll => 'All';

  @override
  String get filterSuccessful => 'Successful';

  @override
  String get filterPending => 'Pending';

  @override
  String get filterFailed => 'Failed';

  @override
  String get filterReversed => 'Reversed';

  @override
  String get filterUnderReview => 'Under review';

  @override
  String get loadMore => 'Load more';

  @override
  String get loading => 'Loading…';

  @override
  String noFilteredActivity(String filter) {
    return 'No $filter activity';
  }

  @override
  String get sampleTransactionsPreview =>
      'Sample transactions are for preview only.';

  @override
  String get tryAnotherFilter =>
      'Try another filter to see your sample activity.';

  @override
  String get transactionsWillAppear => 'Your transactions will appear here.';

  @override
  String get profileSubtitle => 'Your HSK-DATA account details.';

  @override
  String get accountSection => 'ACCOUNT';

  @override
  String get personalDetails => 'Personal details';

  @override
  String get manageAccountInformation => 'Manage your account information';

  @override
  String get security => 'Security';

  @override
  String get pinBiometricsSignin => 'PIN, biometrics and sign-in';

  @override
  String get notifications => 'Notifications';

  @override
  String get chooseNotifications => 'Choose what you hear about';

  @override
  String get supportSection => 'SUPPORT';

  @override
  String get helpSupport => 'Help & support';

  @override
  String get findAnswers => 'Find answers or get in touch';

  @override
  String get preferencesSection => 'PREFERENCES';

  @override
  String get preferencesLabel => 'Preferences';

  @override
  String get themeLanguagePrivacy => 'Theme, language and privacy';

  @override
  String get signOut => 'Sign out';

  @override
  String get appearanceSection => 'APPEARANCE';

  @override
  String get theme => 'Theme';

  @override
  String get language => 'Language';

  @override
  String get languageReviewNotice =>
      'Some translations are machine-translated and need review by a native speaker.';

  @override
  String get englishLanguage => 'English';

  @override
  String get hausaLanguage => 'Hausa';

  @override
  String get yorubaLanguage => 'Yorùbá';

  @override
  String get igboLanguage => 'Igbo';

  @override
  String get privacySection => 'PRIVACY';

  @override
  String get hideBalance => 'Hide balance by default';

  @override
  String get reduceVisualEffects => 'Reduce visual effects';

  @override
  String get couldNotSaveLanguage => 'Could not save the language preference.';

  @override
  String get couldNotLoadPreferences => 'Preferences are unavailable.';
}
