import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../services/app_localizations.dart';

class LanguageSettingsScreen extends StatefulWidget {
  const LanguageSettingsScreen({super.key});
  @override
  State<LanguageSettingsScreen> createState() => _LanguageSettingsScreenState();
}

class _LanguageSettingsScreenState extends State<LanguageSettingsScreen> {
  static const _keyLang = 'app_language';

  static const _languages = [
    {'code': 'en', 'name': 'English', 'native': 'English', 'flag': '🇬🇧'},
    {'code': 'si', 'name': 'Sinhala', 'native': 'සිංහල', 'flag': '🇱🇰'},
    {'code': 'ta', 'name': 'Tamil',   'native': 'தமிழ்', 'flag': '🇱🇰'},
  ];

  String _selected = 'en';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyLang) ?? 'en';
    if (mounted) setState(() => _selected = saved);
  }

  Future<void> _select(String code) async {
    setState(() => _selected = code);
    await AppLocalizations.changeLanguage(code);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Language preference saved'),
          backgroundColor: AppColors.success,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Language')),
      backgroundColor: AppColors.background,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(children: [
              Icon(Icons.info_outline, color: AppColors.primary, size: 18),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Full multi-language support is being rolled out. '
                  'Your preference is saved and will apply when translations are ready.',
                  style: TextStyle(fontSize: 12, color: AppColors.primary),
                ),
              ),
            ]),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2))
              ],
            ),
            child: Column(
              children: _languages.asMap().entries.map((e) {
                final i    = e.key;
                final lang = e.value;
                final isSelected = _selected == lang['code'];
                return Column(
                  children: [
                    InkWell(
                      onTap: () => _select(lang['code']!),
                      borderRadius: BorderRadius.vertical(
                        top: i == 0 ? const Radius.circular(14) : Radius.zero,
                        bottom: i == _languages.length - 1
                            ? const Radius.circular(14)
                            : Radius.zero,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(children: [
                          Text(lang['flag']!,
                              style: const TextStyle(fontSize: 28)),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(lang['name']!,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                        fontSize: 15)),
                                Text(lang['native']!,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textSecondary)),
                              ],
                            ),
                          ),
                          if (isSelected)
                            const Icon(Icons.check_circle,
                                color: AppColors.primary, size: 22)
                          else
                            const Icon(Icons.radio_button_unchecked,
                                color: AppColors.textSecondary, size: 22),
                        ]),
                      ),
                    ),
                    if (i < _languages.length - 1)
                      const Divider(height: 1, indent: 58),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
