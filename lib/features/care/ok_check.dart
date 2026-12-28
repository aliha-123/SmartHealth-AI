import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/sos_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../family/contacts_screen.dart';

const _okNotifId = 7700;
const _okMissNotifId = 7701;

/// "Main theek hoon" daily check: an elderly person living alone taps one button each day so the
/// family knows they are fine. The phone reminds them at the chosen time and again 3 hours later.
/// Sending the message to family needs one tap in the SMS app (automatic SMS would need a server).
bool okCheckOn(AppState s) => s.flag('okCheck');
int okCheckHour(AppState s) => int.tryParse(s.str('okCheckHour') ?? '') ?? 10;

DiaryEntry? okToday(AppState s, String profileId) {
  final today = s.diaryOf('ok', profileId: profileId, days: 1).where((d) => DateUtils.isSameDay(d.time, DateTime.now()));
  return today.isEmpty ? null : today.last;
}

Future<void> scheduleOkCheck(BuildContext context, AppState s) async {
  final n = NotificationService.instance;
  await n.cancel(_okNotifId);
  await n.cancel(_okMissNotifId);
  if (!okCheckOn(s)) return;
  await n.requestPermission();
  final h = okCheckHour(s);
  if (!context.mounted) return;
  await n.daily(_okNotifId, context.tr('ok_notif_title'), context.tr('ok_notif_body'), h, 0);
  await n.daily(_okMissNotifId, context.tr('ok_notif_title'), context.tr('ok_notif_again'), (h + 3) % 24, 0);
}

Future<void> sayImOk(BuildContext context) async {
  final s = context.read<AppState>();
  final p = s.activeProfile;
  if (p == null) return;
  await s.addDiary(DiaryEntry(id: newId(), profileId: p.id, time: DateTime.now(), kind: 'ok'));
  if (!context.mounted) return;
  final nums = s.contacts.where((c) => c.guardian).map((c) => c.phone).toList();
  if (s.flag('okCheckSms', fallback: true) && nums.isNotEmpty) {
    await SosService.sms(nums, context.tr('ok_sms', {'name': p.name}));
  } else if (context.mounted) {
    toast(context, context.tr('ok_saved'));
  }
}

Future<void> sayNeedHelp(BuildContext context) async {
  final s = context.read<AppState>();
  final p = s.activeProfile;
  final nums = s.contacts.where((c) => c.guardian).map((c) => c.phone).toList();
  if (nums.isEmpty) {
    toast(context, context.tr('no_guardians'));
    return;
  }
  final pos = await SosService.location();
  if (!context.mounted) return;
  await SosService.sms(nums, SosService.buildMessage(intro: context.tr('ok_help_sms'), name: p?.name ?? '', pos: pos));
}

/// Home card. Shows only when the daily check is switched on.
class OkCheckCard extends StatelessWidget {
  const OkCheckCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.activeProfile;
    if (p == null) return const SizedBox.shrink();
    if (!okCheckOn(s)) {
      // until it is switched on, a small card shows where to find it
      if (s.flag('okPromptHidden')) return const SizedBox.shrink();
      return AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const IconBubble(Icons.verified_user_rounded, color: AppColors.green),
            gap12,
            Expanded(child: Text(context.tr('ok_prompt_title'), style: context.tt.titleSmall)),
          ]),
          gap8,
          Text(context.tr('ok_prompt_body'), style: context.tt.bodyMedium),
          gap12,
          Row(children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green, minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OkCheckSettingsScreen())),
                child: Text(context.tr('ok_prompt_on')),
              ),
            ),
            gap8,
            TextButton(onPressed: () => s.setFlag('okPromptHidden', true), child: Text(context.tr('ok_prompt_later'))),
          ]),
        ]),
      );
    }
    final done = okToday(s, p.id);
    if (done != null) {
      return AppCard(
        color: AppColors.greenBg,
        child: Row(children: [
          const Icon(Icons.verified_rounded, color: AppColors.green, size: 32),
          gap12,
          Expanded(child: Text(context.tr('ok_done_today', {'time': TimeOfDay.fromDateTime(done.time).format(context)}), style: context.tt.titleSmall)),
        ]),
      );
    }
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('ok_question'), style: context.tt.titleMedium),
        gap12,
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.green, minimumSize: const Size.fromHeight(64), textStyle: context.tt.titleLarge),
          onPressed: () => sayImOk(context),
          icon: const Icon(Icons.thumb_up_alt_rounded, size: 28),
          label: Text(context.tr('ok_button')),
        ),
        gap8,
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.red, minimumSize: const Size.fromHeight(52)),
          onPressed: () => sayNeedHelp(context),
          icon: const Icon(Icons.sos_rounded),
          label: Text(context.tr('ok_need_help')),
        ),
      ]),
    );
  }
}

class OkCheckSettingsScreen extends StatelessWidget {
  const OkCheckSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final guardians = s.contacts.where((c) => c.guardian).length;
    final h = okCheckHour(s);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('ok_title'))),
      body: PageBody(children: [
        Text(context.tr('ok_explain'), style: context.tt.bodyLarge),
        gap12,
        SwitchListTile(
          value: okCheckOn(s),
          title: Text(context.tr('ok_switch')),
          onChanged: (v) async {
            s.setFlag('okCheck', v);
            await scheduleOkCheck(context, s);
          },
        ),
        ListTile(
          enabled: okCheckOn(s),
          leading: const Icon(Icons.alarm_rounded),
          title: Text(context.tr('ok_time')),
          trailing: Text(TimeOfDay(hour: h, minute: 0).format(context), style: context.tt.titleMedium),
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: h, minute: 0));
            if (t == null || !context.mounted) return;
            s.setStr('okCheckHour', '${t.hour}');
            await scheduleOkCheck(context, s);
          },
        ),
        SwitchListTile(
          value: s.flag('okCheckSms', fallback: true),
          title: Text(context.tr('ok_sms_switch')),
          subtitle: Text(context.tr('ok_sms_switch_sub')),
          onChanged: (v) => s.setFlag('okCheckSms', v),
        ),
        ListTile(
          leading: const Icon(Icons.contacts_rounded),
          title: Text(context.tr('guardians')),
          subtitle: Text(guardians == 0 ? context.tr('ok_no_family') : context.tr('ok_family_n', {'n': guardians})),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactsScreen())),
        ),
        gap12,
        InfoBanner(text: context.tr('ok_limit'), icon: Icons.info_outline_rounded),
      ]),
    );
  }
}
