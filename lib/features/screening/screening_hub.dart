import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';
import '../fun/body_explainer_screen.dart';
import '../fun/future_you_screen.dart';
import '../fun/health_garden_screen.dart';
import '../fun/monthly_story_screen.dart';
import '../fun/myth_game_screen.dart';
import '../fun/plate_game_screen.dart';
import '../history/history_screen.dart';
import '../tests/camera_pulse_screen.dart';
import '../tests/cough_counter_screen.dart';
import '../tests/hr_recovery_screen.dart';
import '../tests/sit_stand_screen.dart';
import '../voice/voice_checkup_screen.dart';
import 'anemia_flow.dart';
import 'bp_flow.dart';
import 'diabetes_flow.dart';
import 'jaundice_flow.dart';
import 'respiratory_flow.dart';

void openScreening(BuildContext context, Module m) {
  final Widget page = switch (m) {
    Module.diabetes => const DiabetesFlow(),
    Module.bp => const BpFlow(),
    Module.anemia => const AnemiaFlow(),
    Module.jaundice => const JaundiceFlow(),
    Module.respiratory => const RespiratoryFlow(),
    Module.checkin => const DiabetesFlow(),
  };
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

class ScreeningHub extends StatelessWidget {
  const ScreeningHub({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final mods = [
      (Module.diabetes, 'hub_dm_sub', Icons.bluetooth_rounded),
      (Module.bp, 'hub_bp_sub', Icons.bluetooth_rounded),
      (Module.anemia, 'hub_an_sub', Icons.camera_alt_rounded),
      (Module.jaundice, 'hub_jx_sub', Icons.camera_alt_rounded),
      (Module.respiratory, 'hub_rs_sub', Icons.mic_rounded),
    ];
    return Scaffold(
      body: SafeArea(
        child: PageBody(children: [
          gap8,
          Row(children: [
            Expanded(child: Text(context.tr('hub_title'), style: context.tt.headlineMedium)),
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
              icon: const Icon(Icons.history_rounded),
              label: Text(context.tr('history')),
            ),
          ]),
          Text(context.tr('hub_sub'), style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
          gap16,
          LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth > 820 ? 2 : 1;
            final w = (c.maxWidth - (cols - 1) * 14) / cols;
            return Wrap(spacing: 14, runSpacing: 14, children: [
              for (final (m, sub, devIcon) in mods)
                SizedBox(
                  width: w,
                  child: AppCard(
                    onTap: () => openScreening(context, m),
                    child: Row(children: [
                      Hero(tag: 'mod_${m.name}', child: IconBubble(moduleIcon(m), color: AppColors.module[m], size: 60)),
                      gap16,
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(context.tr(moduleIconLabel(m)), style: context.tt.titleMedium),
                          Text(context.tr(sub), style: context.tt.bodySmall, maxLines: 2),
                          gap8,
                          Row(children: [
                            Icon(devIcon, size: 16, color: context.cs.onSurfaceVariant),
                            gap4,
                            Expanded(
                              child: Text(
                                s.lastResult(m) == null ? context.tr('not_checked_yet') : '${context.tr('last')}: ${timeAgo(context, s.lastResult(m)!.time)}',
                                style: context.tt.labelSmall,
                              ),
                            ),
                            if (s.lastResult(m) != null) TriagePill(s.lastResult(m)!.triage, score: s.lastResult(m)!.score),
                          ]),
                        ]),
                      ),
                      gap8,
                      Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
                    ]),
                  ),
                ),
            ]);
          }),
          SectionHeader(context.tr('fitness_tests'), subtitle: context.tr('fitness_tests_sub')),
          OptionGrid(minTile: 220, children: [
            _TestTile(Icons.mic_rounded, 'vc_title', 'vc_menu_sub', () => const VoiceCheckupScreen()),
            _TestTile(Icons.favorite_rounded, 'pulse_title', 'pulse_menu_sub', () => const CameraPulseScreen()),
            _TestTile(Icons.chair_alt_rounded, 'test_sit_stand', 'test_sit_stand_sub', () => const SitStandScreen()),
            _TestTile(Icons.stairs_rounded, 'test_hr_recovery', 'test_hr_recovery_sub', () => const HrRecoveryScreen()),
            _TestTile(Icons.nightlight_round, 'test_cough_counter', 'test_cough_counter_sub', () => const CoughCounterScreen()),
          ]),
          SectionHeader(context.tr('play_learn'), subtitle: context.tr('play_learn_sub')),
          OptionGrid(minTile: 220, children: [
            _TestTile(Icons.elderly_rounded, 'fy_title', 'fy_menu_sub', () => const FutureYouScreen()),
            _TestTile(Icons.auto_stories_rounded, 'st_menu', 'st_menu_sub', () => const MonthlyStoryScreen()),
            _TestTile(Icons.park_rounded, 'garden_title', 'garden_menu_sub', () => const HealthGardenScreen()),
            _TestTile(Icons.accessibility_new_rounded, 'body_title', 'body_menu_sub', () => const BodyExplainerScreen()),
            _TestTile(Icons.quiz_rounded, 'mf_title', 'mf_menu_sub', () => const MythGameScreen()),
            _TestTile(Icons.restaurant_rounded, 'plate_title', 'plate_menu_sub', () => const PlateGameScreen()),
          ]),
          gap16,
          InfoBanner(text: context.tr('disclaimer_short'), icon: Icons.medical_information_outlined),
        ]),
      ),
    );
  }
}

class _TestTile extends StatelessWidget {
  const _TestTile(this.icon, this.title, this.sub, this.page);
  final IconData icon;
  final String title;
  final String sub;
  final Widget Function() page;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
        child: Row(children: [
          IconBubble(icon, color: const Color(0xFF0E7C86)),
          gap12,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr(title), style: context.tt.titleSmall),
              Text(context.tr(sub), style: context.tt.bodySmall, maxLines: 2),
            ]),
          ),
        ]),
      );
}
