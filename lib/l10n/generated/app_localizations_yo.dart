// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Yoruba (`yo`).
class AppLocalizationsYo extends AppLocalizations {
  AppLocalizationsYo([String locale = 'yo']) : super(locale);

  @override
  String get homeTab => 'Ilé';

  @override
  String get activityTab => 'Ìṣe';

  @override
  String get walletTab => 'Apamọwọ';

  @override
  String get profileTab => 'Àkọọlẹ';

  @override
  String get goodMorning => 'Ẹ káàrọ̀';

  @override
  String get goodAfternoon => 'Ẹ káàsán';

  @override
  String get goodEvening => 'Ẹ kúrọ̀lẹ́';

  @override
  String helloUser(String name) {
    return 'Ẹ káàbọ̀, $name 👋';
  }

  @override
  String get quickActions => 'Àwọn iṣẹ́ kíákíá';

  @override
  String get whatNeedToday => 'Kí ni o nílò lónìí?';

  @override
  String get recentActivity => 'Àwọn ìṣe àìpẹ́';

  @override
  String get seeAll => 'Wo gbogbo rẹ̀';

  @override
  String get walletTitle => 'Apamọwọ rẹ';

  @override
  String get walletSubtitle => 'Àkópọ̀ àlàyé apamọwọ rẹ.';

  @override
  String get moneyIn => 'Owó tó wọlé';

  @override
  String get moneyOut => 'Owó tó jáde';

  @override
  String get noTransactions => 'Kò sí ìdúnàádúrà kankan síbẹ̀.';

  @override
  String get activityTitle => 'Ìṣe';

  @override
  String get activitySubtitle => 'Gbogbo ìṣíkiri owó rẹ ní ibi kan.';

  @override
  String get filterAll => 'Gbogbo rẹ̀';

  @override
  String get filterSuccessful => 'Ó ṣàṣeyọrí';

  @override
  String get filterPending => 'Ń dúró';

  @override
  String get filterFailed => 'Kò ṣàṣeyọrí';

  @override
  String get filterReversed => 'A dá owó padà';

  @override
  String get filterUnderReview => 'A ń ṣàyẹ̀wò';

  @override
  String get loadMore => 'Gbé sí i';

  @override
  String get loading => 'Ń gbé jáde…';

  @override
  String noFilteredActivity(String filter) {
    return 'Kò sí ìṣe $filter';
  }

  @override
  String get sampleTransactionsPreview =>
      'Àwọn àpẹẹrẹ ìdúnàádúrà jẹ́ fún àwòyẹ̀ nìkan.';

  @override
  String get tryAnotherFilter => 'Gbìyànjú àlẹ̀mọ́ míì láti rí àpẹẹrẹ ìṣe rẹ.';

  @override
  String get transactionsWillAppear => 'Àwọn ìdúnàádúrà rẹ yóò hàn níbí.';

  @override
  String get profileSubtitle => 'Àlàyé àkọọlẹ HSK-DATA rẹ.';

  @override
  String get accountSection => 'ÀKỌỌLẸ';

  @override
  String get personalDetails => 'Àlàyé ara ẹni';

  @override
  String get manageAccountInformation => 'Ṣàkóso àlàyé àkọọlẹ rẹ';

  @override
  String get security => 'Ààbò';

  @override
  String get pinBiometricsSignin => 'PIN, ìjẹ́rìí ẹ̀dá àti wíwọlé';

  @override
  String get notifications => 'Ìfitónilétí';

  @override
  String get chooseNotifications => 'Yan ohun tí o fẹ́ gba ìfitónilétí rẹ̀';

  @override
  String get supportSection => 'ÌRÀNṢẸ́';

  @override
  String get helpSupport => 'Ìrànlọ́wọ́ àti àtìlẹ́yìn';

  @override
  String get findAnswers => 'Wá ìdáhùn tàbí kàn sí wa';

  @override
  String get preferencesSection => 'ÀYÀN ÀYÀN RẸ';

  @override
  String get preferencesLabel => 'Àwọn àyàn rẹ';

  @override
  String get themeLanguagePrivacy => 'Àkòrí, èdè àti àṣírí';

  @override
  String get signOut => 'Jáde';

  @override
  String get appearanceSection => 'ÌRÍ';

  @override
  String get theme => 'Àkòrí';

  @override
  String get language => 'Èdè';

  @override
  String get languageReviewNotice =>
      'Ẹ̀rọ ló túmọ̀ àwọn ìtumọ̀ kan; ẹni tó mọ èdè náà dáadáa gbọ́dọ̀ ṣàyẹ̀wò wọn.';

  @override
  String get englishLanguage => 'Gẹ̀ẹ́sì';

  @override
  String get hausaLanguage => 'Hausa';

  @override
  String get yorubaLanguage => 'Yorùbá';

  @override
  String get igboLanguage => 'Igbo';

  @override
  String get privacySection => 'ÀṢÍRÍ';

  @override
  String get hideBalance => 'Fi ìwọ̀ntúnwọ̀nsì pamọ́ nígbà gbogbo';

  @override
  String get reduceVisualEffects => 'Dín ipa ìrí kù';

  @override
  String get couldNotSaveLanguage => 'A kò lè fi àṣàyàn èdè pamọ́.';

  @override
  String get couldNotLoadPreferences => 'A kò lè ṣí àwọn àṣàyàn.';
}
