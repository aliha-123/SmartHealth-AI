
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';

/// QR health card / referral slip (C5): an anonymous summary (no name, no phone) that a health worker
/// can scan offline with any QR reader. Works with no internet.
class QrCardScreen extends StatelessWidget {
  const QrCardScreen({super.key, this.result});
  final ScreeningResult? result;

  /// Plain readable text, so any phone camera or QR scanner shows it without an app.
  /// No name or phone number - only age, sex and results.
  static String payload(AppState s, {ScreeningResult? only}) {
    final p = s.activeProfile!;
    final lang = s.localeCode;
    String t(String k, [Map<String, Object?>? a]) => L10n.tr(lang, k, a);
    final rs = only != null ? [only] : Module.values.map((m) => s.lastResult(m)).whereType<ScreeningResult>().toList();
    final b = StringBuffer()
      ..writeln('SmartHealth AI - ${t('referral_slip')}')
      ..write('${t(p.sexMale ? 'male' : 'female')}, ${p.age} ${t('years')}');
    if (p.bmi != null) b.write(' | BMI ${p.bmi!.toStringAsFixed(1)}');
    b.writeln();
    for (final r in rs) {
      final band = AppColors.watch(r.triage, r.score) ? 'triage_watch' : 'triage_${r.triage.name}';
      b.writeln('');
      b.writeln('${fmtDate(r.time)} - ${t(moduleIconLabel(r.module))}');
      b.writeln(t(r.headline));
      b.write('${t('score')}: ${r.score}/100 - ${t(band)}');
      if (r.inputs['glucose'] != null) b.write(' | ${t('sugar')}: ${(r.inputs['glucose'] as num).round()} mg/dL');
      if (r.details['sys'] != null) b.write(' | BP ${(r.details['sys'] as num).round()}/${(r.details['dia'] as num).round()}');
      if (r.details['hb'] != null) b.write(' | Hb ${r.details['hb']} g/dL');
      b.writeln();
    }
    b
      ..writeln('')
      ..write(t('qr_disclaimer'));
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final data = payload(s, only: result);
    final rs = result != null ? [result!] : Module.values.map((m) => s.lastResult(m)).whereType<ScreeningResult>().toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('qr_card'))),
      body: PageBody(maxWidth: 560, children: [
        AppCard(
          child: Column(children: [
            Text(context.tr('referral_slip'), style: context.tt.titleLarge),
            Text('${s.activeProfile!.age} ${context.tr('years')} • ${context.tr(s.activeProfile!.sexMale ? 'male' : 'female')}', style: context.tt.bodySmall),
            gap16,
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: QrImageView(data: data, size: 240, backgroundColor: Colors.white, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: AppColors.navy), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: AppColors.navy)),
            ),
            gap16,
            for (final r in rs)
              ListTile(
                dense: true,
                leading: Icon(moduleIcon(r.module), color: AppColors.module[r.module]),
                title: Text(context.tr(moduleIconLabel(r.module))),
                subtitle: Text(context.tr(r.headline)),
                trailing: TriagePill(r.triage, score: r.score),
              ),
          ]),
        ),
        gap12,
        InfoBanner(text: context.tr('qr_note'), icon: Icons.lock_outline_rounded),
      ]),
    );
  }
}
