import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Offline first-aid audio cards (H2): each card's steps are read aloud in the user's language.
class FirstAidScreen extends StatelessWidget {
  const FirstAidScreen({super.key});
  static const cards = [
    ('fa_low_sugar', Icons.water_drop_rounded, Color(0xFF6C4CD8), 5),
    ('fa_stroke', Icons.psychology_alt_rounded, Color(0xFFC53030), 5),
    ('fa_high_bp', Icons.favorite_rounded, Color(0xFFE0565B), 4),
    ('fa_breathing', Icons.air_rounded, Color(0xFF2B7FD6), 5),
    ('fa_heart_attack', Icons.heart_broken_rounded, Color(0xFFC53030), 5),
    ('fa_fainting', Icons.airline_seat_flat_rounded, Color(0xFF0E7C86), 4),
    ('fa_heat', Icons.wb_sunny_rounded, Color(0xFFD69E2E), 4),
    ('fa_baby_jaundice', Icons.child_friendly_rounded, Color(0xFFD69E2E), 4),
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('first_aid'))),
        body: PageBody(children: [
          InfoBanner(text: context.tr('first_aid_note'), icon: Icons.info_outline_rounded),
          gap12,
          for (final (key, icon, color, n) in cards) ...[
            AppCard(
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  leading: IconBubble(icon, color: color),
                  title: Text(context.tr(key), style: context.tt.titleMedium),
                  trailing: IconButton.filledTonal(
                    icon: const Icon(Icons.volume_up_rounded),
                    onPressed: () => TtsService.instance.speak(
                        [context.tr(key), for (var i = 1; i <= n; i++) context.tr('${key}_$i')].join('. '), context.lang),
                  ),
                  children: [
                    for (var i = 1; i <= n; i++)
                      ListTile(
                        leading: CircleAvatar(radius: 14, backgroundColor: color.withValues(alpha: 0.15), child: Text('$i', style: TextStyle(color: color, fontWeight: FontWeight.w700))),
                        title: Text(context.tr('${key}_$i'), style: context.tt.bodyLarge),
                      ),
                  ],
                ),
              ),
            ),
            gap12,
          ],
          InfoBanner(text: context.tr('first_aid_call'), icon: Icons.call_rounded, color: AppColors.red),
        ]),
      );
}
