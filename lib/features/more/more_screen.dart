import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../community/community_screen.dart';
import '../community/lhw_screen.dart';
import '../emergency/care_finder_screen.dart';
import '../emergency/first_aid_screen.dart';
import '../emergency/medical_id_screen.dart';
import '../family/family_screen.dart';
import '../history/history_screen.dart';
import '../reports/reports_screen.dart';
import 'ai_info_screen.dart';
import 'demo_tour_screen.dart';
import 'devices_screen.dart';
import 'privacy_screen.dart';
import 'settings_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    Widget tile(IconData icon, String key, Widget Function() page, {Color? color, String? sub}) => AppCard(
          padding: const EdgeInsets.all(14),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
          child: Row(children: [
            IconBubble(icon, color: color, size: 42),
            gap12,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr(key), style: context.tt.titleSmall),
                if (sub != null) Text(context.tr(sub), style: context.tt.bodySmall, maxLines: 2),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: context.cs.onSurfaceVariant),
          ]),
        );
    return Scaffold(
      body: SafeArea(
        child: PageBody(children: [
          gap8,
          Text(context.tr('nav_more'), style: context.tt.headlineMedium),
          gap12,
          tile(Icons.play_circle_fill_rounded, 'tour_title', () => const DemoTourScreen(), color: AppColors.teal, sub: 'tour_menu_sub'),
          gap12,
          // quick language + theme switch, always visible
          AppCard(
            child: Column(children: [
              Row(children: [
                const Icon(Icons.translate_rounded),
                gap12,
                Expanded(child: Text(context.tr('language'), style: context.tt.titleSmall)),
              ]),
              gap8,
              Segmented<String>(values: L10n.languages, labels: L10n.languages.map((l) => L10n.names[l]!).toList(), value: s.localeCode, onChanged: (v) => s.localeCode = v),
              gap12,
              Row(children: [
                const Icon(Icons.dark_mode_rounded),
                gap12,
                Expanded(child: Text(context.tr('appearance'), style: context.tt.titleSmall)),
              ]),
              gap8,
              Segmented<ThemeMode>(
                values: const [ThemeMode.system, ThemeMode.light, ThemeMode.dark],
                labels: [context.tr('theme_auto'), context.tr('theme_light'), context.tr('theme_dark')],
                value: s.themeMode,
                onChanged: (v) => s.themeMode = v,
              ),
            ]),
          ),
          SectionHeader(context.tr('my_health_records')),
          OptionGrid(minTile: 300, children: [
            tile(Icons.family_restroom_rounded, 'family', () => const FamilyScreen(), color: const Color(0xFF6C4CD8)),
            tile(Icons.history_rounded, 'history', () => const HistoryScreen()),
            tile(Icons.description_rounded, 'reports', () => const ReportsScreen(), color: AppColors.red),
            tile(Icons.badge_rounded, 'medical_id', () => const MedicalIdScreen(), color: AppColors.red),
          ]),
          SectionHeader(context.tr('community')),
          OptionGrid(minTile: 300, children: [
            tile(Icons.volunteer_activism_rounded, 'lhw_mode', () => const LhwScreen(), color: const Color(0xFFD69E2E), sub: 'lhw_mode_sub'),
            tile(Icons.map_rounded, 'community_dashboard', () => const CommunityScreen(), color: const Color(0xFF2B7FD6), sub: 'community_dashboard_sub'),
            tile(Icons.local_hospital_rounded, 'care_finder', () => const CareFinderScreen(), color: const Color(0xFF2B7FD6)),
            tile(Icons.medical_information_rounded, 'first_aid', () => const FirstAidScreen(), color: AppColors.red),
          ]),
          SectionHeader(context.tr('settings')),
          OptionGrid(minTile: 300, children: [
            tile(Icons.watch_rounded, 'devices', () => const DevicesScreen(), color: const Color(0xFF2B7FD6), sub: 'devices_sub'),
            tile(Icons.tune_rounded, 'settings', () => const SettingsScreen(), sub: 'settings_sub'),
            tile(Icons.lock_rounded, 'privacy_data', () => const PrivacyScreen(), color: AppColors.green, sub: 'privacy_data_sub'),
            tile(Icons.psychology_rounded, 'ai_info', () => const AiInfoScreen(), color: const Color(0xFF6C4CD8), sub: 'ai_info_sub'),
          ]),
          gap24,
          Center(child: Text('SmartHealth AI v1.0 • ${context.tr('made_for_rural')}', style: context.tt.bodySmall)),
        ]),
      ),
    );
  }
}
