import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/i18n.dart';

void main() {
  group('system language resolution', () {
    test('uses Russian for Russian system locales', () {
      expect(resolveUiLanguage('ru'), 'ru');
      expect(resolveUiLanguage('RU'), 'ru');
    });

    test('uses English for English and unsupported locales', () {
      expect(resolveUiLanguage('en'), 'en');
      expect(resolveUiLanguage('fi'), 'en');
      expect(resolveUiLanguage(null), 'en');
    });

    test('uses the first supported locale from the ordered system list', () {
      expect(resolveUiLanguageFromLocales(['ru', 'en']), 'ru');
      expect(resolveUiLanguageFromLocales(['en', 'ru']), 'en');
    });

    test('skips unsupported preferred locales', () {
      expect(resolveUiLanguageFromLocales(['et', 'ru', 'en']), 'ru');
    });

    test('defaults to English when no supported system locale is available', () {
      expect(resolveUiLanguageFromLocales(null), 'en');
      expect(resolveUiLanguageFromLocales([]), 'en');
      expect(resolveUiLanguageFromLocales(['et', 'fi']), 'en');
    });

    test('system preference follows the supplied device locales', () {
      expect(resolveUiLanguagePreference('system', ['ru']), 'ru');
      expect(resolveUiLanguagePreference('system', ['et', 'ru']), 'ru');
      expect(resolveUiLanguagePreference('system', ['fi']), 'en');
    });

    test('manual language preference overrides system locales', () {
      expect(resolveUiLanguagePreference('en', ['ru']), 'en');
      expect(resolveUiLanguagePreference('ru', ['en']), 'ru');
    });
  });
}
