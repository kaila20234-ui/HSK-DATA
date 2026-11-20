import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hsk_data/l10n/generated/app_localizations.dart';

void main() {
  test('core translations are available in all supported languages', () {
    final locales = [
      ('en', 'Home', 'Language'),
      ('ha', 'Gida', 'Harshe'),
      ('yo', 'Ilé', 'Èdè'),
      ('ig', 'Ụlọ', 'Asụsụ'),
    ];

    for (final (code, home, language) in locales) {
      final strings = lookupAppLocalizations(Locale(code));
      expect(strings.homeTab, home);
      expect(strings.language, language);
      expect(strings.languageReviewNotice, isNotEmpty);
    }
  });
}
