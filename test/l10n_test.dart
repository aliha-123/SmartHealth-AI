import 'package:flutter_test/flutter_test.dart';
import 'package:smarthealth_ai/core/l10n/l10n.dart';
import 'package:smarthealth_ai/core/l10n/strings_en.dart';
import 'package:smarthealth_ai/core/l10n/strings_hnd.dart';
import 'package:smarthealth_ai/core/l10n/strings_ur.dart';

void main() {
  test('Urdu has every English key', () {
    final missing = stringsEn.keys.where((k) => !stringsUr.containsKey(k)).toList();
    expect(missing, isEmpty);
  });
  test('Hindko keys all exist in English', () {
    expect(stringsHnd.keys.where((k) => !stringsEn.containsKey(k)).toList(), isEmpty);
  });
  test('placeholders are kept in translations', () {
    final re = RegExp(r'\{[a-z]+\}');
    for (final e in stringsEn.entries) {
      final want = re.allMatches(e.value).map((m) => m.group(0)).toSet();
      for (final map in [stringsUr, stringsHnd]) {
        final t = map[e.key];
        if (t == null) continue;
        expect(re.allMatches(t).map((m) => m.group(0)).toSet(), want, reason: e.key);
      }
    }
  });
  test('Hindko falls back to Urdu', () {
    expect(L10n.tr('hnd', 'kb_what_diabetes'), stringsUr['kb_what_diabetes']);
    expect(L10n.tr('hnd', 'nav_home'), stringsHnd['nav_home']);
  });
}
