import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../chat/chat_screen.dart';
import '../food/food_screen.dart';
import '../food/ramadan_screen.dart';
import '../radio/sehat_radio_screen.dart';
import 'checkin_screen.dart';
import 'checkup_calendar_screen.dart';
import 'medicine_screen.dart';
import 'ok_check.dart';
import 'reminders_screen.dart';
import 'supplies_screen.dart';
import 'voice_diary_screen.dart';
import 'walk_timer_screen.dart';

/// Daily care hub: habits, medicines, food, reminders, chatbot.
class CareScreen extends StatelessWidget {
  const CareScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final lowMeds = s.medicines.where((m) => m.profileId == s.activeProfileId && m.active && m.daysLeft <= 5).length;
    final lowSup = s.supplies.where((x) => x.daysLeft <= 7).length;
    Widget tile(IconData icon, String title, String sub, Color color, Widget Function() page, {String? badge}) => AppCard(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
          child: Row(children: [
            IconBubble(icon, color: color, size: 50),
            gap16,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr(title), style: context.tt.titleSmall),
                Text(context.tr(sub), style: context.tt.bodySmall, maxLines: 2),
              ]),
            ),
            if (badge != null) Badge(label: Text(badge), backgroundColor: AppColors.red),
          ]),
        );
    return Scaffold(
      body: SafeArea(
        child: PageBody(children: [
          gap8,
          Text(context.tr('nav_care'), style: context.tt.headlineMedium),
          Text(context.tr('care_sub'), style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
          gap16,
          AppCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatScreen())),
            gradient: LinearGradient(colors: context.isDark ? [const Color(0xFF12304D), const Color(0xFF0E5C64)] : [const Color(0xFF125E8A), AppColors.teal]),
            child: Row(children: [
              const DrSehat(size: 70),
              gap16,
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('chat_title'), style: context.tt.titleLarge?.copyWith(color: Colors.white)),
                  Text(context.tr('chat_card_sub'), style: context.tt.bodySmall?.copyWith(color: Colors.white70)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ]),
          ),
          SectionHeader(context.tr('dr_sehat_corner')),
          OptionGrid(minTile: 300, children: [
            tile(Icons.radio_rounded, 'radio_title', 'radio_sub', const Color(0xFF3B2F7A), () => const SehatRadioScreen()),
            tile(Icons.verified_user_rounded, 'ok_title', 'ok_settings_sub', AppColors.green, () => const OkCheckSettingsScreen()),
          ]),
          SectionHeader(context.tr('daily_habits')),
          OptionGrid(minTile: 300, children: [
            tile(Icons.mood_rounded, 'daily_checkin', 'daily_checkin_sub', AppColors.teal, () => const CheckinScreen()),
            tile(Icons.directions_walk_rounded, 'walk_timer', 'walk_timer_sub', AppColors.green, () => const WalkTimerScreen()),
            tile(Icons.mic_rounded, 'voice_diary', 'voice_diary_sub', const Color(0xFF6C4CD8), () => const VoiceDiaryScreen()),
            tile(Icons.notifications_active_rounded, 'reminders', 'reminders_sub', const Color(0xFFE07A2E), () => const RemindersScreen()),
          ]),
          SectionHeader(context.tr('medicines_supplies')),
          OptionGrid(minTile: 300, children: [
            tile(Icons.medication_rounded, 'medicines', 'medicines_sub', const Color(0xFFE0565B), () => const MedicineScreen(), badge: lowMeds > 0 ? '$lowMeds' : null),
            tile(Icons.inventory_2_rounded, 'supplies', 'supplies_sub', const Color(0xFF2B7FD6), () => const SuppliesScreen(), badge: lowSup > 0 ? '$lowSup' : null),
            tile(Icons.event_note_rounded, 'checkup_calendar', 'checkup_calendar_sub', const Color(0xFF0E7C86), () => const CheckupCalendarScreen()),
          ]),
          SectionHeader(context.tr('food')),
          OptionGrid(minTile: 300, children: [
            tile(Icons.restaurant_menu_rounded, 'meal_plans', 'meal_plans_sub', AppColors.green, () => const FoodScreen()),
            tile(Icons.nightlight_round, 'ramadan_check', 'ramadan_check_sub', const Color(0xFF6C4CD8), () => const RamadanScreen()),
          ]),
        ]),
      ),
    );
  }
}
