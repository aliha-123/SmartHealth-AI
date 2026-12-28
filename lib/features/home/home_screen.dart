import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ai/engines.dart';
import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/devices/health_service.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/widget_service.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';
import '../care/checkin_screen.dart';
import '../care/ok_check.dart';
import '../community/lhw_screen.dart';
import '../care/medicine_screen.dart';
import '../chat/chat_screen.dart';
import '../emergency/sos_screen.dart';
import '../family/family_screen.dart';
import '../readings/add_reading_sheet.dart';
import '../radio/sehat_radio_screen.dart';
import '../result/result_screen.dart';
import '../screening/screening_hub.dart';
import '../shell/app_shell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _syncing = false;

  Future<void> _syncWatch() async {
    final s = context.read<AppState>();
    final p = s.activeProfile;
    if (p == null || !HealthService.instance.supported) return;
    setState(() => _syncing = true);
    final list = await HealthService.instance.sync(p.id);
    final existing = s.readings.map((r) => r.id).toSet();
    for (final r in list) {
      if (!existing.contains(r.id)) await s.addReading(r);
    }
    if (mounted) setState(() => _syncing = false);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.read<AppState>().flag('watchConnected')) _syncWatch();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.activeProfile!;
    final hour = DateTime.now().hour;
    final greet = hour < 12 ? 'good_morning' : (hour < 17 ? 'good_afternoon' : 'good_evening');
    final lastRed = Module.values
        .map((m) => s.lastResult(m))
        .whereType<ScreeningResult>()
        .where((r) => r.triage == Triage.red && DateTime.now().difference(r.time).inHours < 48)
        .toList();
    final followUp = s.resultsOf().where((r) =>
        r.triage != Triage.green && !r.followUpAsked && DateTime.now().difference(r.time).inDays >= 14).toList();
    final heart = combinedHeartRisk(s.lastResult(Module.diabetes), s.lastResult(Module.bp));
    final insight = weeklyInsight(s, p.id);
    final season = seasonalAlert(DateTime.now(), p);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _syncWatch,
          child: PageBody(children: [
            gap8,
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr(greet), style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
                  Text(p.name, style: context.tt.headlineMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              if (_syncing) const Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
              IconButton.filledTonal(
                tooltip: context.tr('chat_title'),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatScreen())),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
              ),
              gap8,
              _ProfileSwitcher(profile: p),
            ]),
            gap16,
            for (final r in lastRed) ...[_RedAlert(result: r), gap12],
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(68), textStyle: context.tt.titleLarge, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
              onPressed: () => AppShell.go(context, 1),
              icon: const Icon(Icons.health_and_safety_rounded, size: 30),
              label: Text(context.tr('check_my_health')),
            ),
            gap12,
            const OkCheckCard(),
            gap12,
            const SehatRadioCard(),
            gap12,
            if (s.lhwMode) ...[
              AppCard(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LhwScreen())),
                child: Row(children: [
                  const IconBubble(Icons.volunteer_activism_rounded, color: Color(0xFF6C4CD8)),
                  gap12,
                  Expanded(child: Text(context.tr('lhw_home_card'), style: context.tt.titleSmall)),
                  const Icon(Icons.chevron_right_rounded),
                ]),
              ),
              gap12,
            ],
            if (heart != null && heart.warn) ...[
              InfoBanner(text: context.tr('heart_risk_warning', {'score': heart.score}), icon: Icons.monitor_heart_rounded, color: AppColors.red),
              gap12,
            ],
            for (final r in followUp.take(1)) ...[_FollowUpCard(result: r), gap12],
            _MissionCard(profile: p),
            gap12,
            _RightTimeCard(),
            if (season != null) ...[gap12, InfoBanner(text: context.tr(season), icon: Icons.thermostat_rounded, color: AppColors.amber)],
            SectionHeader(context.tr('my_health'), action: context.tr('check_now'), onAction: () => AppShell.go(context, 1)),
            _ModuleGrid(),
            SectionHeader(context.tr('latest_readings')),
            _TodayMetrics(profileId: p.id),
            gap12,
            _StreakCard(profileId: p.id),
            if (insight != null) ...[
              gap12,
              AppCard(
                child: Row(children: [
                  const IconBubble(Icons.lightbulb_rounded, color: AppColors.amber),
                  gap16,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(context.tr('weekly_insight'), style: context.tt.labelMedium),
                      Text(context.tr(insight.key, insight.args), style: context.tt.titleSmall),
                    ]),
                  ),
                ]),
              ),
            ],
            SectionHeader(context.tr('quick_actions')),
            OptionGrid(minTile: 160, children: [
              _QuickAction(Icons.add_chart_rounded, 'log_reading', () => showAddReading(context)),
              _QuickAction(Icons.mood_rounded, 'daily_checkin', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CheckinScreen()))),
              _QuickAction(Icons.medication_rounded, 'medicines', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MedicineScreen()))),
              _QuickAction(Icons.family_restroom_rounded, 'family', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyScreen()))),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(children: [IconBubble(icon, size: 40), gap12, Expanded(child: Text(context.tr(label), style: context.tt.titleSmall))]),
      );
}

class _ProfileSwitcher extends StatelessWidget {
  const _ProfileSwitcher({required this.profile});
  final Profile profile;
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: () => showModalBottomSheet(
          context: context,
          builder: (c) {
            final s = c.watch<AppState>();
            return SafeArea(
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
                Text(c.tr('switch_profile'), style: c.tt.titleLarge),
                gap12,
                for (final p in s.profiles)
                  ListTile(
                    leading: ProfileAvatar(profile: p),
                    title: Text(p.name),
                    subtitle: Text(p.isBaby ? c.tr('newborn') : '${p.age} ${c.tr('years')} • ${c.tr('rel_${p.relation}')}'),
                    trailing: p.id == s.activeProfileId ? Icon(Icons.check_circle_rounded, color: c.cs.primary) : null,
                    onTap: () {
                      s.setActiveProfile(p.id);
                      Navigator.pop(c);
                    },
                  ),
                ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.add)),
                  title: Text(c.tr('add_family_member')),
                  onTap: () {
                    Navigator.pop(c);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyScreen(openAdd: true)));
                  },
                ),
              ]),
            );
          },
        ),
        child: ProfileAvatar(profile: profile, radius: 24),
      );
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.profile, this.radius = 20});
  final Profile profile;
  final double radius;
  static const colors = [AppColors.teal, Color(0xFF6C4CD8), Color(0xFFE0565B), Color(0xFF2B7FD6), Color(0xFFD69E2E), Color(0xFF1F7A45)];
  @override
  Widget build(BuildContext context) {
    final c = colors[profile.avatarColor % colors.length];
    return CircleAvatar(
      radius: radius,
      backgroundColor: c.withValues(alpha: 0.15),
      child: profile.isBaby
          ? Icon(Icons.child_friendly_rounded, color: c, size: radius)
          : Text(profile.name.isEmpty ? '?' : profile.name.characters.first.toUpperCase(),
              style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: radius * 0.8)),
    );
  }
}

class _RedAlert extends StatelessWidget {
  const _RedAlert({required this.result});
  final ScreeningResult result;
  @override
  Widget build(BuildContext context) => AppCard(
        color: AppColors.triageBg(Triage.red, context.theme.brightness),
        border: AppColors.red,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 30),
            gap12,
            Expanded(child: Text(context.tr(result.headline), style: context.tt.titleMedium?.copyWith(color: AppColors.red))),
          ]),
          gap8,
          Text(context.tr('red_go_now'), style: context.tt.bodyMedium),
          gap12,
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.red),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen())),
                icon: const Icon(Icons.call_rounded),
                label: Text(context.tr('call_1122')),
              ),
            ),
            gap12,
            OutlinedButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ResultScreen(result: result, fresh: false))),
              child: Text(context.tr('details')),
            ),
          ]),
        ]),
      );
}

/// Closed-loop referral (C7): two weeks after a yellow/red result, ask whether they visited the clinic.
class _FollowUpCard extends StatelessWidget {
  const _FollowUpCard({required this.result});
  final ScreeningResult result;
  @override
  Widget build(BuildContext context) {
    void answer(String a) {
      result.followUpAsked = true;
      result.followUpAnswer = a;
      context.read<AppState>().updateResult(result);
      toast(context, context.tr(a == 'no' ? 'followup_please_go' : 'followup_thanks'));
    }

    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconBubble(Icons.local_hospital_rounded, color: AppColors.amber),
          gap12,
          Expanded(
            child: Text(context.tr('followup_q', {'module': context.tr(moduleIconLabel(result.module))}), style: context.tt.titleSmall),
          ),
        ]),
        gap12,
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.tonal(onPressed: () => answer('yes'), child: Text(context.tr('yes_visited'))),
          OutlinedButton(onPressed: () => answer('no'), child: Text(context.tr('not_yet'))),
        ]),
      ]),
    );
  }
}

/// One short check per day (D1).
class _MissionCard extends StatelessWidget {
  const _MissionCard({required this.profile});
  final Profile profile;
  static Module? missionFor(DateTime d) => switch (d.weekday) {
        DateTime.monday => Module.diabetes,
        DateTime.tuesday => Module.bp,
        DateTime.wednesday => Module.checkin,
        DateTime.thursday => Module.respiratory,
        DateTime.friday => Module.bp,
        DateTime.saturday => Module.diabetes,
        _ => null,
      };
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = missionFor(DateTime.now());
    final today = DateTime.now();
    bool doneToday(Module mod) => mod == Module.checkin
        ? s.diaryOf('checkin').any((d) => d.time.year == today.year && d.time.month == today.month && d.time.day == today.day)
        : s.resultsOf(module: mod).any((r) => r.time.year == today.year && r.time.month == today.month && r.time.day == today.day);
    final done = m != null && doneToday(m);
    final title = m == null ? context.tr('mission_review') : context.tr('mission_${m.name}');
    final all = s.resultsOf();
    final lastR = all.isEmpty ? null : all.last;
    WidgetService.update(
      mission: done ? context.tr('mission_done') : title,
      last: lastR == null ? '' : '${context.tr('mod_${lastR.module.name}')}: ${lastR.score}/100',
      streak: '${s.streak()} ${context.tr('day_streak')}',
    );
    return AppCard(
      gradient: LinearGradient(
        colors: context.isDark ? [const Color(0xFF0E5C64), const Color(0xFF12304D)] : [AppColors.teal, const Color(0xFF125E8A)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('todays_mission'), style: context.tt.labelMedium?.copyWith(color: Colors.white70)),
            gap4,
            Text(title, style: context.tt.titleLarge?.copyWith(color: Colors.white)),
            gap4,
            Text(context.tr(done ? 'mission_done' : 'mission_under_minute'), style: context.tt.bodySmall?.copyWith(color: Colors.white70)),
            gap12,
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.teal, minimumSize: const Size(120, 44)),
              onPressed: () {
                if (m == null) {
                  AppShell.go(context, 2);
                } else if (m == Module.checkin) {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const CheckinScreen()));
                } else {
                  openScreening(context, m);
                }
              },
              child: Text(context.tr(done ? 'do_again' : 'start')),
            ),
          ]),
        ),
        gap12,
        Stack(alignment: Alignment.center, children: [
          const DrSehat(size: 96),
          if (done) const Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 16, backgroundColor: AppColors.green, child: Icon(Icons.check, color: Colors.white))),
        ]),
      ]),
    );
  }
}

/// Right-time check (I1): the watch shows you have been resting -> good moment for a BP reading.
class _RightTimeCard extends StatefulWidget {
  @override
  State<_RightTimeCard> createState() => _RightTimeCardState();
}

class _RightTimeCardState extends State<_RightTimeCard> {
  bool? _resting;
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!context.read<AppState>().flag('watchConnected')) return;
    final now = DateTime.now();
    final steps = await HealthService.instance.stepsBetween(now.subtract(const Duration(minutes: 6)), now);
    if (mounted) setState(() => _resting = steps != null && steps < 15);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = DateTime.now();
    final bpToday = s.readingsOf('bp').any((r) => r.time.year == today.year && r.time.month == today.month && r.time.day == today.day);
    if (_resting != true || bpToday) return const SizedBox.shrink();
    return AppCard(
      onTap: () => openScreening(context, Module.bp),
      child: Row(children: [
        const IconBubble(Icons.watch_rounded, color: Color(0xFF2B7FD6)),
        gap16,
        Expanded(child: Text(context.tr('right_time_bp'), style: context.tt.titleSmall)),
        const Icon(Icons.chevron_right_rounded),
      ]),
    );
  }
}

class _ModuleGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final mods = [Module.diabetes, Module.bp, Module.anemia, Module.jaundice, Module.respiratory];
    return OptionGrid(minTile: 190, children: [
      for (final m in mods)
        Builder(builder: (context) {
          final r = s.lastResult(m);
          final color = AppColors.module[m]!;
          return AppCard(
            padding: const EdgeInsets.all(14),
            onTap: () => r == null
                ? openScreening(context, m)
                : Navigator.push(context, MaterialPageRoute(builder: (_) => ResultScreen(result: r, fresh: false))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [IconBubble(moduleIcon(m), color: color, size: 38), const Spacer(), if (r != null) TriagePill(r.triage, score: r.score)]),
              gap12,
              Text(context.tr(moduleIconLabel(m)), style: context.tt.titleSmall),
              Text(r == null ? context.tr('not_checked_yet') : timeAgo(context, r.time), style: context.tt.bodySmall),
              if (r != null) ...[
                gap8,
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                      value: r.score / 100, minHeight: 6, color: AppColors.risk(r.triage, r.score), backgroundColor: context.cs.surfaceContainerHigh),
                ),
              ],
            ]),
          );
        }),
    ]);
  }
}

class _TodayMetrics extends StatelessWidget {
  const _TodayMetrics({required this.profileId});
  final String profileId;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final steps = s.lastReading('steps', profileId: profileId);
    final hr = s.lastReading('pulse', profileId: profileId);
    final sleep = s.lastReading('sleep', profileId: profileId);
    final glu = s.lastReading('glucose', profileId: profileId);
    final bp = s.lastReading('bp', profileId: profileId);
    // Readings older than 7 days are shown with their age; empty tiles invite the user to add one.
    String? sub(Reading? r) => r == null ? context.tr('no_reading_tap') : timeAgo(context, r.time);
    return OptionGrid(minTile: 150, children: [
      MetricTile(icon: Icons.water_drop_rounded, label: context.tr('sugar_full'), value: glu == null ? '—' : glu.value.round().toString(), unit: glu == null ? null : 'mg/dL', color: AppColors.module[Module.diabetes], sub: sub(glu), onTap: () => showAddReading(context, type: 'glucose')),
      MetricTile(icon: Icons.speed_rounded, label: context.tr('blood_pressure'), value: bp == null ? '—' : '${bp.value.round()}/${bp.value2?.round()}', color: AppColors.module[Module.bp], sub: sub(bp), onTap: () => showAddReading(context, type: 'bp')),
      MetricTile(icon: Icons.favorite_rounded, label: context.tr('heart_rate'), value: hr == null ? '—' : hr.value.round().toString(), unit: hr == null ? null : 'bpm', color: const Color(0xFFE0565B), sub: sub(hr), onTap: () => showAddReading(context, type: 'pulse')),
      MetricTile(icon: Icons.directions_walk_rounded, label: context.tr('steps'), value: steps == null ? '—' : steps.value.round().toString(), color: const Color(0xFF1F7A45), sub: steps == null ? context.tr('connect_watch') : timeAgo(context, steps.time)),
      MetricTile(icon: Icons.bedtime_rounded, label: context.tr('sleep'), value: sleep == null ? '—' : sleep.value.toStringAsFixed(1), unit: sleep == null ? null : context.tr('hours_short'), color: const Color(0xFF6C4CD8), sub: sleep == null ? context.tr('connect_watch') : timeAgo(context, sleep.time)),
    ]);
  }
}

/// Forgiving streak + weekly score (D4): goal is 5 of 7 days with a free skip day.
class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.profileId});
  final String profileId;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final days = s.activeDaysThisWeek();
    final streak = s.streak();
    return AppCard(
      child: Row(children: [
        SizedBox(
          width: 64,
          height: 64,
          child: Stack(alignment: Alignment.center, children: [
            CircularProgressIndicator(value: (days / 5).clamp(0, 1), strokeWidth: 7, backgroundColor: context.cs.surfaceContainerHigh, color: AppColors.green),
            Text('$days/7', style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700)),
          ]),
        ),
        gap16,
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('weekly_goal', {'days': days}), style: context.tt.titleSmall),
            Text(context.tr(days >= 5 ? 'weekly_goal_done' : 'weekly_goal_left', {'left': (5 - days).clamp(0, 5)}), style: context.tt.bodySmall),
          ]),
        ),
        Column(children: [
          const Icon(Icons.local_fire_department_rounded, color: Color(0xFFE07A2E), size: 28),
          Text('$streak', style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700, fontSize: 18)),
          Text(context.tr('day_streak'), style: context.tt.labelSmall),
        ]),
      ]),
    );
  }
}
