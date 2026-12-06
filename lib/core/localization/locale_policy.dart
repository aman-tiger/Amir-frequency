import 'dart:ui';

/// App language follows the user's preferred device languages, not IP,
/// storefront currency or physical country. A saved in-app choice takes priority.
class LocalePolicy {
  static const supported = {
    'en_US',
    'es_ES',
    'es_MX',
    'pt_BR',
    'fr_FR',
    'de_DE',
    'it_IT',
    'tr_TR',
    'ko_KR',
    'zh_CN',
    'ja_JP',
    'ru_RU',
  };
  static const fallback = Locale('en', 'US');
  static const _defaultRegions = {
    'en': 'US',
    'es': 'ES',
    'pt': 'BR',
    'fr': 'FR',
    'de': 'DE',
    'it': 'IT',
    'tr': 'TR',
    'ko': 'KR',
    'zh': 'CN',
    'ja': 'JP',
    'ru': 'RU',
  };

  static Locale resolve(List<Locale> preferred) {
    for (final locale in preferred) {
      final language = locale.languageCode.toLowerCase();
      final region = locale.countryCode?.toUpperCase();
      final script = locale.scriptCode?.toLowerCase();
      // Only Simplified Chinese is translated. Do not silently represent it as
      // Traditional Chinese; try the next preferred language instead.
      if (language == 'zh' &&
          (script == 'hant' ||
              (script == null && const {'TW', 'HK', 'MO'}.contains(region)))) {
        continue;
      }
      if (region != null && supported.contains('${language}_$region')) {
        return Locale(language, region);
      }
      final defaultRegion = _defaultRegions[language];
      if (defaultRegion != null) return Locale(language, defaultRegion);
    }
    return fallback;
  }
}
