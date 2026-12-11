import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AppLanguage {
  const AppLanguage({
    required this.locale,
    required this.name,
    required this.nativeName,
    required this.flag,
    required this.ttsLocale,
  });

  final Locale locale;
  final String name;
  final String nativeName;
  final String flag;
  final String ttsLocale;

  String get code => locale.languageCode;
}

const List<AppLanguage> kSupportedLanguages = [
  AppLanguage(
    locale: Locale('en'),
    name: 'English',
    nativeName: 'English',
    flag: '🇬🇧',
    ttsLocale: 'en-US',
  ),
  AppLanguage(
    locale: Locale('hi'),
    name: 'Hindi',
    nativeName: 'हिन्दी',
    flag: '🇮🇳',
    ttsLocale: 'hi-IN',
  ),
  AppLanguage(
    locale: Locale('mr'),
    name: 'Marathi',
    nativeName: 'मराठी',
    flag: '🇮🇳',
    ttsLocale: 'mr-IN',
  ),
  AppLanguage(
    locale: Locale('te'),
    name: 'Telugu',
    nativeName: 'తెలుగు',
    flag: '🇮🇳',
    ttsLocale: 'te-IN',
  ),
  AppLanguage(
    locale: Locale('ta'),
    name: 'Tamil',
    nativeName: 'தமிழ்',
    flag: '🇮🇳',
    ttsLocale: 'ta-IN',
  ),
  AppLanguage(
    locale: Locale('bn'),
    name: 'Bengali',
    nativeName: 'বাংলা',
    flag: '🇮🇳',
    ttsLocale: 'bn-IN',
  ),
  AppLanguage(
    locale: Locale('kn'),
    name: 'Kannada',
    nativeName: 'ಕನ್ನಡ',
    flag: '🇮🇳',
    ttsLocale: 'kn-IN',
  ),
  AppLanguage(
    locale: Locale('es'),
    name: 'Spanish',
    nativeName: 'Español',
    flag: '🇪🇸',
    ttsLocale: 'es-ES',
  ),
];

class LocaleNotifier extends StateNotifier<Locale> {
  LocaleNotifier(this._storage) : super(const Locale('en')) {
    _loadSavedLocale();
  }

  final FlutterSecureStorage _storage;
  static const _storageKey = 'snakecare_selected_locale';
  bool _hasExplicitSelection = false;

  Future<void> _loadSavedLocale() async {
    try {
      final code = await _storage.read(key: _storageKey);
      if (code != null && code.isNotEmpty) {
        final match = kSupportedLanguages.any((l) => l.code == code);
        if (match && !_hasExplicitSelection) {
          state = Locale(code);
        }
      }
    } catch (_) {
      // Fallback to default
    }
  }

  Future<void> setLocale(Locale newLocale) async {
    final language = kSupportedLanguages.firstWhere(
      (item) => item.code == newLocale.languageCode,
      orElse: () => kSupportedLanguages.first,
    );
    _hasExplicitSelection = true;
    state = language.locale;
    try {
      await _storage.write(key: _storageKey, value: language.code);
    } catch (_) {}
  }

  Future<void> setLanguageByCode(String code) async {
    final lang = kSupportedLanguages.firstWhere(
      (l) => l.code == code,
      orElse: () => kSupportedLanguages.first,
    );
    await setLocale(lang.locale);
  }
}

final storageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

final localeProvider = StateNotifierProvider<LocaleNotifier, Locale>((ref) {
  final storage = ref.watch(storageProvider);
  return LocaleNotifier(storage);
});

final currentLanguageProvider = Provider<AppLanguage>((ref) {
  final currentLocale = ref.watch(localeProvider);
  return kSupportedLanguages.firstWhere(
    (l) => l.code == currentLocale.languageCode,
    orElse: () => kSupportedLanguages.first,
  );
});
