import 'package:chaos_bandpack/ui/prefs.dart';
import 'package:chaos_bandpack/ui/theme/tone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('旧外观迁入简洁，其他偏好保留', () async {
    SharedPreferences.setMockInitialValues({
      'theme_style': 'apple',
      'apple_nav_glass': true,
      'appearance': 'dark',
      'nav_labels': false,
      'normalize': false,
    });
    var prefs = await UiPrefs.load();
    expect(prefs.style, ThemeStyle.studio);
    expect(prefs.appearance, Appearance.dark);
    expect(prefs.navLabels, isFalse);
    expect(prefs.defaultNormalize, isFalse);
    expect(prefs.floatingDock, isTrue);
    prefs.setFloatingDock(false);
    prefs.setStyle(ThemeStyle.paper);
    prefs = await UiPrefs.load();
    expect(prefs.style, ThemeStyle.paper);
    expect(prefs.floatingDock, isFalse);
    expect(prefs.navLabels, isFalse);
  });
}
