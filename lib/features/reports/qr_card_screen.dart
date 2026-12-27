import 'dart:convert';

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

  static String payload(AppState s, {ScreeningResult? only}) {
    final p = s.activeProfile!;
    final rs = only != null ? [only] : Module.values.map((m) => s.lastResult(m)).whereType<ScreeningResult>().toList();
    return jsonEncode({
      'app': 'SmartHealthAI',
      'v': 1,
      'age': p.age,
      'sex': p.sexMale ? 'M' : 'F',
      if (p.bmi != null) 'bmi': double.parse(p.bmi!.toStringAsFixed(1)),
      'res': [
        for (final r in rs)
          {
            'm': r.module.name,
            'd': fmtDate(r.time),
            's': r.score,
            't': r.triage.name[0].toUpperCase(),
            'h': r.headline,
            if (r.inputs['glucose'] != null) 'glu': r.inputs['glucose'],
            if (r.details['sys'] != null) 'bp': '${(r.details['sys'] as num).round()}/${(r.details['dia'] as num).round()}',
            if (r.details['hb'] != null) 'hb': r.details['hb'],
          }
      ],
    });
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
                trailing: TriagePill(r.triage),
              ),
          ]),
        ),
        gap12,
        InfoBanner(text: context.tr('qr_note'), icon: Icons.lock_outline_rounded),
      ]),
    );
  }
}
