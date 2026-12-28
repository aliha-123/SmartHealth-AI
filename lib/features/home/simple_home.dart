import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../care/medicine_box_screen.dart';
import '../care/ok_check.dart';
import '../chat/chat_screen.dart';
import '../emergency/sos_screen.dart';
import '../readings/add_reading_sheet.dart';
import '../screening/screening_hub.dart';
import '../voice/voice_checkup_screen.dart';

/// Simple mode: for elderly or first-time users. Six huge buttons that each speak their name when
/// pressed, plus a big SOS. Everything else stays in the normal app (switch back in Settings).
class SimpleHome extends StatelessWidget {
  const SimpleHome({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.activeProfile;
    void go(String label, Widget Function() page) {
      if (s.voiceGuide) TtsService.instance.speak(context.tr(label), context.lang);
      Navigator.push(context, MaterialPageRoute(builder: (_) => page()));
    }

    final buttons = <(IconData, String, Color, VoidCallback)>[
      (Icons.water_drop_rounded, 'simple_sugar', AppColors.module[Module.diabetes]!, () => openScreening(context, Module.diabetes)),
      (Icons.speed_rounded, 'simple_bp', AppColors.module[Module.bp]!, () => openScreening(context, Module.bp)),
      (Icons.mic_rounded, 'simple_voice', const Color(0xFF6C4CD8), () => go('simple_voice', () => const VoiceCheckupScreen())),
      (Icons.medication_rounded, 'simple_medicine', const Color(0xFF1F7A45), () => go('simple_medicine', () => const MedicineBoxScreen())),
      (Icons.add_chart_rounded, 'simple_add', const Color(0xFF2B7BB9), () => showAddReading(context)),
      (Icons.chat_rounded, 'simple_ask', AppColors.teal, () => go('simple_ask', () => const ChatScreen())),
    ];

    return Scaffold(
      body: SafeArea(
        child: PageBody(maxWidth: 640, children: [
          Row(children: [
            const DrSehat(size: 56),
            gap12,
            Expanded(child: Text(context.tr('simple_hello', {'name': p?.name ?? ''}), style: context.tt.headlineSmall)),
          ]),
          gap16,
          const OkCheckCard(),
          gap12,
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 1.0,
            children: [
              for (final b in buttons)
                Material(
                  color: b.$3.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: b.$4,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(b.$1, size: 56, color: b.$3),
                        gap12,
                        Text(context.tr(b.$2), textAlign: TextAlign.center, style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ),
            ],
          ),
          gap16,
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red, minimumSize: const Size.fromHeight(76), textStyle: context.tt.headlineSmall),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen())),
            icon: const Icon(Icons.sos_rounded, size: 36),
            label: Text(context.tr('simple_sos')),
          ),
          gap16,
          TextButton.icon(
            onPressed: () => s.setFlag('simpleMode', false),
            icon: const Icon(Icons.dashboard_rounded),
            label: Text(context.tr('simple_exit')),
          ),
        ]),
      ),
    );
  }
}
