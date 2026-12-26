import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;

/// The two grounds the app is read on.
///
/// The light one is the app's own: warm paper, ink, a red accent. The dark one is the same page at
/// night, not a different design: the same ink-and-type hierarchy, the same accent doing the same
/// job, a warm near-black instead of a blue-grey one, because the light ground is warm and a cold
/// dark ground next to it reads as a different app.
enum AppBrightness { light, dark }

class Palette {
  Palette._();

  static AppBrightness mode = AppBrightness.light;
  static bool get isDark => mode == AppBrightness.dark;

  static const Color lightPaper = Color(0xFFF7F2E7);
  static const Color lightInk = Color(0xFF191612);
  static const Color lightInkSoft = Color(0xFF6B6154);
  static const Color lightRule = Color(0xFFD8CEBD);
  static const Color lightAccent = Color(0xFFC0412B);

  static const Color darkPaper = Color(0xFF14120F);
  static const Color darkInk = Color(0xFFEFE7D8);
  static const Color darkInkSoft = Color(0xFFA2988A);
  static const Color darkRule = Color(0xFF3B342B);
  static const Color darkAccent = Color(0xFFE0704F);

  static Color get paper => isDark ? darkPaper : lightPaper;
  static Color get ink => isDark ? darkInk : lightInk;
  static Color get inkSoft => isDark ? darkInkSoft : lightInkSoft;
  static Color get rule => isDark ? darkRule : lightRule;
  static Color get accent => isDark ? darkAccent : lightAccent;
}

/// The app's colours, read through the current mode. Every screen names these, so one switch
/// repaints the whole app without a second set of screens.
Color get kPaper => Palette.paper;
Color get kInk => Palette.ink;
Color get kInkSoft => Palette.inkSoft;
Color get kRule => Palette.rule;
Color get kAccent => Palette.accent;

/// Holds the mode and remembers it, the way the language is remembered.
class PaletteController extends ChangeNotifier {
  PaletteController(this._mode) {
    Palette.mode = _mode;
    instance = this;
  }

  /// The one controller the app loaded, so a switch anywhere can reach it without threading it
  /// through every screen. Set on construction, which only main does.
  static PaletteController? instance;

  AppBrightness _mode;
  AppBrightness get mode => _mode;

  static const _channel = MethodChannel('awtar/state');
  static const _key = 'brightness';

  static Future<PaletteController> load() async {
    String? raw;
    try {
      raw = await _channel.invokeMethod<String>('load', {'key': _key});
    } catch (_) {
      raw = null;
    }
    return PaletteController(raw == 'dark' ? AppBrightness.dark : AppBrightness.light);
  }

  Future<void> set(AppBrightness mode) async {
    if (mode == _mode) return;
    _mode = mode;
    Palette.mode = mode;
    notifyListeners();
    try {
      await _channel.invokeMethod<dynamic>(
          'save', {'key': _key, 'value': mode == AppBrightness.dark ? 'dark' : 'light'});
    } on MissingPluginException {
      // no platform side (web, tests): the choice lasts for the session
    } on PlatformException {
      // a read-only store must not take the screen down
    }
  }
}

/// Reads the current mode inside the tree, so a switch can be built anywhere.
class ThemeScope extends InheritedNotifier<PaletteController> {
  const ThemeScope({super.key, required PaletteController controller, required super.child})
      : super(notifier: controller);

  static PaletteController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemeScope>()?.notifier;
}
