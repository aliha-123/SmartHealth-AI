import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'strings_en.dart';
import 'strings_extra.dart';
import 'strings_hnd.dart';
import 'strings_ur.dart';

/// Three app languages: Urdu (default), English and Hindko. Urdu and Hindko are written right to left.
/// Hindko has no Flutter system translations, so Material/Cupertino widgets use Urdu for it.
class L10n {
  static const languages = ['ur', 'en', 'hnd'];
  static const names = {'ur': 'اردو', 'en': 'English', 'hnd': 'ہندکو'};

  static const supportedLocales = [Locale('ur'), Locale('en'), Locale('hnd')];

  static const delegates = <LocalizationsDelegate<dynamic>>[
    _FallbackMaterial(),
    _FallbackCupertino(),
    _FallbackWidgets(),
  ];

  static Locale localeOf(String code) => Locale(code);

  static String tr(String lang, String key, [Map<String, Object?>? args]) {
    var s = switch (lang) {
          'ur' => stringsUr[key] ?? stringsUrExtra[key],
          'hnd' => stringsHnd[key] ?? stringsUr[key] ?? stringsUrExtra[key],
          _ => stringsEn[key] ?? stringsEnExtra[key],
        } ??
        stringsEn[key] ??
        stringsEnExtra[key] ??
        key;
    if (args != null) {
      args.forEach((k, v) => s = s.replaceAll('{$k}', '${v ?? ''}'));
    }
    return s;
  }
}

extension TrContext on BuildContext {
  String get lang {
    final code = Localizations.localeOf(this).languageCode;
    return L10n.languages.contains(code) ? code : 'en';
  }

  bool get isRtl => lang != 'en';

  String tr(String key, [Map<String, Object?>? args]) => L10n.tr(lang, key, args);
}

class _FallbackMaterial extends LocalizationsDelegate<MaterialLocalizations> {
  const _FallbackMaterial();
  @override
  bool isSupported(Locale locale) => L10n.languages.contains(locale.languageCode);
  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      GlobalMaterialLocalizations.delegate.load(locale.languageCode == 'hnd' ? const Locale('ur') : locale);
  @override
  bool shouldReload(covariant LocalizationsDelegate<MaterialLocalizations> old) => false;
}

class _FallbackCupertino extends LocalizationsDelegate<CupertinoLocalizations> {
  const _FallbackCupertino();
  @override
  bool isSupported(Locale locale) => L10n.languages.contains(locale.languageCode);
  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      GlobalCupertinoLocalizations.delegate.load(locale.languageCode == 'hnd' ? const Locale('ur') : locale);
  @override
  bool shouldReload(covariant LocalizationsDelegate<CupertinoLocalizations> old) => false;
}

class _FallbackWidgets extends LocalizationsDelegate<WidgetsLocalizations> {
  const _FallbackWidgets();
  @override
  bool isSupported(Locale locale) => L10n.languages.contains(locale.languageCode);
  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      GlobalWidgetsLocalizations.delegate.load(locale.languageCode == 'hnd' ? const Locale('ur') : locale);
  @override
  bool shouldReload(covariant LocalizationsDelegate<WidgetsLocalizations> old) => false;
}
