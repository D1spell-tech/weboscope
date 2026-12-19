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
  });
}
