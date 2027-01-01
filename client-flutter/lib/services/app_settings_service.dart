import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'app_strings.dart';

/// Persisted user preferences for UntouchDesk Android.
class AppSettingsService extends ChangeNotifier {
  static const _themeKey = 'untouchdesk_theme_mode_v1';
  static const _touchEffectKey = 'untouchdesk_show_touch_effect_v1';
  static const _languageKey = 'untouchdesk_language_v1';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  ThemeMode _themeMode = ThemeMode.system;
  bool _showTouchEffect = true;
  AppLanguage _language = AppLanguage.en;

  ThemeMode get themeMode => _themeMode;
  bool get showTouchEffect => _showTouchEffect;
  AppLanguage get language => _language;
  AppStrings get strings => AppStrings(_language);

  Future<void> init() async {
    try {
      final savedTheme = await _storage.read(key: _themeKey);
      _themeMode = switch (savedTheme) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      };
      final savedTouch = await _storage.read(key: _touchEffectKey);
      if (savedTouch != null) {
        _showTouchEffect = savedTouch != 'false';
      }
      final savedLang = await _storage.read(key: _languageKey);
      _language = savedLang == 'id' ? AppLanguage.id : AppLanguage.en;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    try {
      await _storage.write(key: _themeKey, value: mode.name);
    } catch (_) {}
  }

  Future<void> setShowTouchEffect(bool enabled) async {
    if (_showTouchEffect == enabled) return;
    _showTouchEffect = enabled;
    notifyListeners();
    try {
      await _storage.write(key: _touchEffectKey, value: enabled ? 'true' : 'false');
    } catch (_) {}
  }

  Future<void> setLanguage(AppLanguage lang) async {
    if (_language == lang) return;
    _language = lang;
    notifyListeners();
    try {
      await _storage.write(key: _languageKey, value: lang.name);
    } catch (_) {}
  }
}
