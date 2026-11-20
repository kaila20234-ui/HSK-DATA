// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hausa (`ha`).
class AppLocalizationsHa extends AppLocalizations {
  AppLocalizationsHa([String locale = 'ha']) : super(locale);

  @override
  String get homeTab => 'Gida';

  @override
  String get activityTab => 'Ayyuka';

  @override
  String get walletTab => 'Walati';

  @override
  String get profileTab => 'Bayanan martaba';

  @override
  String get goodMorning => 'Ina kwana';

  @override
  String get goodAfternoon => 'Ina yini';

  @override
  String get goodEvening => 'Barka da yamma';

  @override
  String helloUser(String name) {
    return 'Sannu, $name 👋';
  }

  @override
  String get quickActions => 'Ayyuka masu sauri';

  @override
  String get whatNeedToday => 'Me kake buƙata yau?';

  @override
  String get recentActivity => 'Ayyukan baya-bayan nan';

  @override
  String get seeAll => 'Duba duka';

  @override
  String get walletTitle => 'Walat ɗinka';

  @override
  String get walletSubtitle => 'Taƙaitaccen bayani game da walat ɗinka.';

  @override
  String get moneyIn => 'Kuɗin da ya shigo';

  @override
  String get moneyOut => 'Kuɗin da ya fita';

  @override
  String get noTransactions => 'Babu ciniki tukuna.';

  @override
  String get activityTitle => 'Ayyuka';

  @override
  String get activitySubtitle => 'Duk motsin kuɗinka a wuri guda.';

  @override
  String get filterAll => 'Duka';

  @override
  String get filterSuccessful => 'An yi nasara';

  @override
  String get filterPending => 'Yana jira';

  @override
  String get filterFailed => 'Ya gaza';

  @override
  String get filterReversed => 'An mayar';

  @override
  String get filterUnderReview => 'Ana dubawa';

  @override
  String get loadMore => 'Ɗora ƙari';

  @override
  String get loading => 'Ana lodawa…';

  @override
  String noFilteredActivity(String filter) {
    return 'Babu ayyukan $filter';
  }

  @override
  String get sampleTransactionsPreview =>
      'Misalan ciniki don samfoti ne kawai.';

  @override
  String get tryAnotherFilter => 'Gwada wani tacewa don ganin misalan ayyuka.';

  @override
  String get transactionsWillAppear => 'Cinikin ka zai bayyana a nan.';

  @override
  String get profileSubtitle => 'Bayanan asusunka na HSK-DATA.';

  @override
  String get accountSection => 'ASUSU';

  @override
  String get personalDetails => 'Bayanan mutum';

  @override
  String get manageAccountInformation => 'Sarrafa bayanan asusunka';

  @override
  String get security => 'Tsaro';

  @override
  String get pinBiometricsSignin => 'PIN, tantancewar halitta da shiga';

  @override
  String get notifications => 'Sanarwa';

  @override
  String get chooseNotifications => 'Zaɓi sanarwar da kake so';

  @override
  String get supportSection => 'TAIMAKO';

  @override
  String get helpSupport => 'Taimako da goyon baya';

  @override
  String get findAnswers => 'Nemo amsoshi ko tuntube mu';

  @override
  String get preferencesSection => 'ABUBUWAN DA KA FI SO';

  @override
  String get preferencesLabel => 'Zaɓuɓɓuka';

  @override
  String get themeLanguagePrivacy => 'Jigo, harshe da sirri';

  @override
  String get signOut => 'Fita';

  @override
  String get appearanceSection => 'BAYYANARWA';

  @override
  String get theme => 'Jigo';

  @override
  String get language => 'Harshe';

  @override
  String get languageReviewNotice =>
      'An fassara wasu rubutu ta na\'ura; mai magana da harshen asali ya duba su.';

  @override
  String get englishLanguage => 'Turanci';

  @override
  String get hausaLanguage => 'Hausa';

  @override
  String get yorubaLanguage => 'Yarbanci';

  @override
  String get igboLanguage => 'Igbo';

  @override
  String get privacySection => 'SIRRI';

  @override
  String get hideBalance => 'Ɓoye ma\'auni ta tsohuwa';

  @override
  String get reduceVisualEffects => 'Rage tasirin gani';

  @override
  String get couldNotSaveLanguage => 'Ba a iya ajiye zaɓin harshe ba.';

  @override
  String get couldNotLoadPreferences => 'Ba a iya samun saitunan zaɓi ba.';
}
