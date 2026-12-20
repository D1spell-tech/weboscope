import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:weboscope/core/store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('theme preferences default safely and persist', () async {
    final registry = Registry();
    await registry.load();

    expect(registry.themeModePreference, 'dark');
    expect(registry.themeColorPreference, 'teal');

    await registry.setThemeModePreference('system');
    await registry.setThemeColorPreference('dynamic');

    final restored = Registry();
    await restored.load();

    expect(restored.themeModePreference, 'system');
    expect(restored.themeColorPreference, 'dynamic');
  });

  test('unknown theme preferences are ignored', () async {
    final registry = Registry();
    await registry.load();

    await registry.setThemeModePreference('ultra-dark');
    await registry.setThemeColorPreference('rainbow');

    expect(registry.themeModePreference, 'dark');
    expect(registry.themeColorPreference, 'teal');
  });
}
