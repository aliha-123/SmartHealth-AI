import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/notification_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';

/// Check-up calendar (D11): reminds when HbA1c, eye, kidney, foot and other tests are due.
class CheckupCalendarScreen extends StatelessWidget {
  const CheckupCalendarScreen({super.key});

  /// test key -> months between tests (ADA / WHO PEN guidance for people with diabetes or high BP).
  static const tests = {
    'test_hba1c': 3,
    'test_eye': 12,
    'test_kidney': 12,
    'test_foot': 12,
    'test_lipids': 12,
    'test_hb': 6,
    'test_bp_clinic': 3,
  };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final pid = s.activeProfileId;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('checkup_calendar'))),
      body: PageBody(maxWidth: 760, children: [
        InfoBanner(text: context.tr('checkup_explain')),
        gap12,
        for (final e in tests.entries) ...[
          Builder(builder: (context) {
            final key = 'last_${e.key}_$pid';
            final last = s.str(key) == null ? null : DateTime.tryParse(s.str(key)!);
            final due = last?.add(Duration(days: 30 * e.value));
            final overdue = due != null && due.isBefore(DateTime.now());
            return AppCard(
              child: Row(children: [
                IconBubble(Icons.event_available_rounded, color: overdue ? AppColors.red : AppColors.teal),
                gap12,
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr(e.key), style: context.tt.titleSmall),
                    Text(context.tr('every_months', {'n': e.value}), style: context.tt.bodySmall),
                    Text(
                      last == null ? context.tr('never_done') : '${context.tr('next_due')}: ${fmtDate(due!)}',
                      style: context.tt.bodySmall?.copyWith(color: overdue ? AppColors.red : null, fontWeight: overdue ? FontWeight.w700 : null),
                    ),
                  ]),
                ),
                TextButton(
                  onPressed: () async {
                    final d = await showDatePicker(context: context, firstDate: DateTime(2015), lastDate: DateTime.now(), initialDate: DateTime.now());
                    if (d == null || !context.mounted) return;
                    s.setStr(key, d.toIso8601String());
                    await NotificationService.instance.once(key.hashCode & 0x7fffffff, context.tr(e.key), context.tr('test_due_now'),
                        d.add(Duration(days: 30 * e.value)).add(const Duration(hours: 10)));
                  },
                  child: Text(context.tr('mark_done')),
                ),
              ]),
            );
          }),
          gap8,
        ],
      ]),
    );
  }
}
