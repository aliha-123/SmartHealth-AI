import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';

/// Strip and supply tracker (D10): strips, lancets, batteries; warns before they run out or expire.
class SuppliesScreen extends StatelessWidget {
  const SuppliesScreen({super.key});
  static const kinds = ['strips', 'lancets', 'cuff_batteries', 'insulin_pens', 'needles'];

  Future<void> _edit(BuildContext context, Supply? x) async {
    var kind = x?.kind ?? 'strips';
    final count = TextEditingController(text: x == null ? '' : '${x.count}'), perDay = TextEditingController(text: x == null ? '2' : x.perDay.toString());
    DateTime? expiry = x?.expiry;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(c.tr('supplies')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: kind,
              items: [for (final k in kinds) DropdownMenuItem(value: k, child: Text(c.tr('sup_$k')))],
              onChanged: (v) => set(() => kind = v!),
            ),
            gap12,
            NumberField(label: c.tr('how_many_left'), controller: count, decimal: false),
            gap12,
            NumberField(label: c.tr('used_per_day'), controller: perDay),
            gap12,
            OutlinedButton.icon(
              icon: const Icon(Icons.event_busy_rounded),
              label: Text(expiry == null ? c.tr('expiry_date') : fmtDate(expiry!)),
              onPressed: () async {
                final d = await showDatePicker(context: c, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 1500)));
                if (d != null) set(() => expiry = d);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('save'))),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<AppState>().saveSupply(Supply(id: x?.id ?? newId(), kind: kind, count: int.tryParse(count.text) ?? 0, perDay: double.tryParse(perDay.text) ?? 1, expiry: expiry));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('supplies'))),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(context, null), icon: const Icon(Icons.add), label: Text(context.tr('add'))),
      body: PageBody(maxWidth: 760, children: [
        if (s.supplies.isEmpty) EmptyState(icon: Icons.inventory_2_rounded, title: context.tr('no_supplies'), body: context.tr('supplies_sub')),
        for (final x in s.supplies) ...[
          Builder(builder: (context) {
            final expSoon = x.expiry != null && x.expiry!.difference(DateTime.now()).inDays <= 30;
            final low = x.daysLeft <= 7;
            return AppCard(
              onTap: () => _edit(context, x),
              child: Row(children: [
                IconBubble(Icons.inventory_2_rounded, color: low || expSoon ? AppColors.red : AppColors.teal),
                gap12,
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('sup_${x.kind}'), style: context.tt.titleSmall),
                    Text('${x.count} • ${context.tr('lasts_days', {'n': x.daysLeft})}${x.expiry == null ? '' : ' • ${context.tr('expires')} ${fmtDate(x.expiry!)}'}', style: context.tt.bodySmall),
                    if (low) Text(context.tr('running_out'), style: context.tt.bodySmall?.copyWith(color: AppColors.red)),
                    if (expSoon) Text(context.tr('expiring_soon'), style: context.tt.bodySmall?.copyWith(color: AppColors.red)),
                  ]),
                ),
                IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () {
                  x.count = (x.count - 1).clamp(0, 99999);
                  s.saveSupply(x);
                }),
                IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: () => s.deleteSupply(x.id)),
              ]),
            );
          }),
          gap8,
        ],
      ]),
    );
  }
}
