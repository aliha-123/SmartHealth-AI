import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/prayer_times.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';

/// Reminders (D2) - all local and offline - with prayer-time anchoring (D3).
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  static const items = [
    ('rem_mission', 101, 'fajr', 30),
    ('rem_sugar_fasting', 102, 'fajr', 10),
    ('rem_walk_after_meal', 103, 'zuhr', 20),
    ('rem_checkin', 104, 'isha', 15),
    ('rem_bp_evening', 105, 'maghrib', 40),
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final city = s.str('city') ?? 'Haripur';
    final (lat, lng) = PrayerTimes.cities[city]!;
    final times = PrayerTimes(lat: lat, lng: lng, tz: 5).forDate(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('reminders'))),
      body: PageBody(maxWidth: 760, children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconBubble(Icons.mosque_rounded),
              gap12,
              Expanded(child: Text(context.tr('prayer_times_city'), style: context.tt.titleSmall)),
              DropdownButton<String>(
                value: city,
                underline: const SizedBox.shrink(),
                items: [for (final c in PrayerTimes.cities.keys) DropdownMenuItem(value: c, child: Text(c))],
                onChanged: (v) => s.setStr('city', v!),
              ),
            ]),
            gap12,
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in ['fajr', 'zuhr', 'asr', 'maghrib', 'isha'])
                Chip(label: Text('${context.tr('prayer_$p')} ${fmtTime(times[p]!)}')),
            ]),
            gap8,
            Text(context.tr('prayer_method_note'), style: context.tt.bodySmall),
          ]),
        ),
        gap12,
        for (final (key, id, prayer, offset) in items) ...[
          Builder(builder: (context) {
            final on = s.flag('rem_$id');
            final t = times[prayer]!.add(Duration(minutes: offset));
            return AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: SwitchListTile(
                value: on,
                title: Text(context.tr(key)),
                subtitle: Text(context.tr('after_prayer_min', {'p': context.tr('prayer_$prayer'), 'm': offset, 't': fmtTime(t)})),
                onChanged: (v) async {
                  s.setFlag('rem_$id', v);
                  if (v) {
                    await NotificationService.instance.requestPermission();
                    if (context.mounted) await NotificationService.instance.daily(id, 'SmartHealth AI', context.tr(key), t.hour, t.minute);
                  } else {
                    await NotificationService.instance.cancel(id);
                  }
                },
              ),
            );
          }),
          gap8,
        ],
        gap8,
        InfoBanner(text: context.tr('reminders_offline_note'), icon: Icons.wifi_off_rounded),
      ]),
    );
  }
}
