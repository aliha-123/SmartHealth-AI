import 'package:flutter/material.dart';

import '../../core/ai/tree_model.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// AI transparency: what each model does, which Asian dataset trained it, and how well it did on
/// people it never saw (internal test, external countries, no-device scenarios). Numbers come straight
/// from the model files shipped in the app.
class AiInfoScreen extends StatelessWidget {
  const AiInfoScreen({super.key});

  static const info = {
    'diabetes_future': ('China health check-up cohort (211,812 adults, Dryad, CC0)', Icons.water_drop_rounded, Color(0xFF6C4CD8)),
    'diabetes_now': ('Bangladesh DiaHealth (5,373 adults, Mendeley)', Icons.water_drop_outlined, Color(0xFF6C4CD8)),
    'hypertension': ('China health check-up cohort (211,789 adults)', Icons.favorite_rounded, Color(0xFFE0565B)),
    'anemia_cbc': ('Lucknow (India) + Dhaka (Bangladesh) blood reports (1,326)', Icons.bloodtype_rounded, Color(0xFFC2185B)),
    'anemia_eyelid': ('Ghana eyelid photos, duplicates removed (497) - beta', Icons.remove_red_eye_rounded, Color(0xFFC2185B)),
    'jaundice_bili': ('NeoJaundice, China (2,235 photos of 745 newborns)', Icons.wb_sunny_rounded, Color(0xFFD69E2E)),
    'jaundice_treat': ('NeoJaundice, China', Icons.wb_sunny_outlined, Color(0xFFD69E2E)),
    'resp_cough': ('Coswara, IISc Bangalore, India (2,529 people)', Icons.record_voice_over_rounded, Color(0xFF2B7FD6)),
    'resp_breath': ('Coswara, India (2,291 people)', Icons.air_rounded, Color(0xFF2B7FD6)),
    'resp_lung': ('SPRSound, Shanghai (2,496 recordings)', Icons.hearing_rounded, Color(0xFF2B7FD6)),
  };

  String _metric(String k, Map v) {
    if (v['auc'] != null) return 'AUC ${(v['auc'] as num).toStringAsFixed(2)}';
    if (v['cv_auc'] != null) return 'AUC ${(v['cv_auc'] as num).toStringAsFixed(2)} (5-fold)';
    if (v['cv_mae'] != null) return 'MAE ${(v['cv_mae'] as num).toStringAsFixed(1)} mg/dL • r ${(v['cv_corr'] as num).toStringAsFixed(2)}';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final reg = ModelRegistry.instance;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('ai_info'))),
      body: PageBody(children: [
        InfoBanner(text: context.tr('ai_info_intro'), icon: Icons.psychology_rounded),
        gap12,
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth > 820 ? 2 : 1;
          final w = (c.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final name in ModelRegistry.names)
              SizedBox(
                width: w,
                child: AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      IconBubble(info[name]!.$2, color: info[name]!.$3),
                      gap12,
                      Expanded(child: Text(reg[name].description, style: context.tt.titleSmall)),
                    ]),
                    gap8,
                    Text('${context.tr('trained_on')}: ${info[name]!.$1}', style: context.tt.bodySmall),
                    Text('${context.tr('model_type')}: XGBoost • ${reg[name].features.length} ${context.tr('inputs')}', style: context.tt.bodySmall),
                    gap8,
                    for (final e in reg[name].validation.entries)
                      if (e.value is Map && _metric(e.key, e.value as Map).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(children: [
                            Icon(Icons.verified_rounded, size: 16, color: e.key.startsWith('external') ? AppColors.green : context.cs.primary),
                            gap8,
                            Expanded(child: Text(context.tr('val_${e.key}'), style: context.tt.bodySmall)),
                            Text(_metric(e.key, e.value as Map), style: context.tt.labelMedium?.copyWith(color: context.cs.onSurface), textDirection: TextDirection.ltr),
                          ]),
                        ),
                    if (reg[name].validation.containsKey('cv_auc') || reg[name].validation.containsKey('cv_mae'))
                      Text(_metric('', reg[name].validation), style: context.tt.labelMedium, textDirection: TextDirection.ltr),
                  ]),
                ),
              ),
          ]);
        }),
        gap16,
        InfoBanner(text: context.tr('ai_info_rules'), icon: Icons.rule_rounded, color: AppColors.amber),
        gap8,
        InfoBanner(text: context.tr('ai_info_child_finding'), icon: Icons.science_outlined),
      ]),
    );
  }
}
