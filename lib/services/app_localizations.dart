import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Singleton localisation service.
///
/// Usage:
///   await AppLocalizations.load();          // call once in initState or main
///   AppLocalizations.t('welcome_title')     // returns translated string
///   await AppLocalizations.changeLanguage('si');
class AppLocalizations {
  AppLocalizations._();

  static final AppLocalizations _instance = AppLocalizations._();

  Map<String, String> _strings = {};
  String _lang = 'en';

  static const _prefKey = 'app_language';

  /// The currently active language code.
  static String get currentLang => _instance._lang;

  /// Notifier — listen to this in widgets to rebuild when language changes.
  static final localeNotifier = _LanguageNotifier();

  /// Load translations from SharedPreferences (or default to 'en').
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final lang  = prefs.getString(_prefKey) ?? 'en';
    await _loadLang(lang);
  }

  /// Translate a key. Returns the key itself if not found.
  static String t(String key) => _instance._strings[key] ?? key;

  /// Change language, save to prefs, and reload strings.
  static Future<void> changeLanguage(String lang) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, lang);
    await _loadLang(lang);
    localeNotifier._notify(lang);
  }

  static Future<void> _loadLang(String lang) async {
    final validLangs = {'en', 'si', 'ta'};
    final target = validLangs.contains(lang) ? lang : 'en';
    try {
      final jsonStr = await rootBundle.loadString('assets/translations/$target.json');
      final map = json.decode(jsonStr) as Map<String, dynamic>;
      _instance._strings = map.map((k, v) => MapEntry(k, v.toString()));
      _instance._lang = target;
    } catch (_) {
      _instance._lang = target;
    }
  }
}

class _LanguageNotifier {
  final _listeners = <void Function(String)>[];

  void addListener(void Function(String) fn) => _listeners.add(fn);
  void removeListener(void Function(String) fn) => _listeners.remove(fn);
  void _notify(String lang) { for (final fn in List.of(_listeners)) fn(lang); }
}
