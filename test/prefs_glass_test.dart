import 'package:chaos_bandpack/ui/prefs.dart';
import 'package:chaos_bandpack/ui/theme/tone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Apple 风格默认使用玻璃，两种风格的开关分别保存', () async {
    SharedPreferences.setMockInitialValues(
        {'theme_style': 'apple', 'nav_glass': false});
    var prefs = await UiPrefs.load();
    expect(prefs.navGlass, isTrue);
    prefs.setGlassTint(140);
    expect(prefs.glassTint, 100); // 越界夹住
    prefs.setGlassTint(-20);
    expect(prefs.glassTint, 0);
    prefs.setGlassBlur(30);
    expect(prefs.glassBlur, 30);
    prefs.setNavGlass(false);
    expect(prefs.navGlass, isFalse);
    prefs = await UiPrefs.load();
    expect(prefs.navGlass, isFalse);
    expect(prefs.glassBlur, 30);
    prefs.setStyle(ThemeStyle.paper);
    expect(prefs.navGlass, isFalse);
    prefs.setNavGlass(true);
    expect(prefs.navGlass, isTrue);
    prefs.setStyle(ThemeStyle.apple);
    expect(prefs.navGlass, isFalse);
  });
}
