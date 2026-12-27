import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';

/// Family care tasks (G3): a shared list of who buys medicine, who goes to the clinic.
class CareTasksScreen extends StatelessWidget {
  const CareTasksScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final t = TextEditingController(), who = TextEditingController();
    DateTime? due;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(d.tr('add_task')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: t, decoration: InputDecoration(labelText: d.tr('task'), hintText: d.tr('task_hint'))),
            gap12,
            TextField(controller: who, decoration: InputDecoration(labelText: d.tr('who'))),
            gap12,
            OutlinedButton.icon(
              icon: const Icon(Icons.event_rounded),
              label: Text(due == null ? d.tr('due_date') : fmtDate(due!)),
              onPressed: () async {
                final x = await showDatePicker(context: d, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                if (x != null) set(() => due = x);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(d.tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(d.tr('save'))),
          ],
        ),
      ),
    );
    if (ok == true && t.text.trim().isNotEmpty && context.mounted) {
      await context.read<AppState>().saveTask(CareTask(id: newId(), title: t.text.trim(), assignee: who.text.trim(), due: due));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tasks = [...s.tasks]..sort((a, b) => a.done == b.done ? (a.due ?? DateTime(2100)).compareTo(b.due ?? DateTime(2100)) : (a.done ? 1 : -1));
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('care_tasks'))),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _add(context), icon: const Icon(Icons.add_task_rounded), label: Text(context.tr('add_task'))),
      body: PageBody(maxWidth: 760, children: [
        if (tasks.isEmpty) EmptyState(icon: Icons.task_alt_rounded, title: context.tr('no_tasks'), body: context.tr('no_tasks_body')),
        for (final t in tasks) ...[
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: CheckboxListTile(
              value: t.done,
              onChanged: (v) {
                t.done = v ?? false;
                s.saveTask(t);
              },
              title: Text(t.title, style: context.tt.titleSmall?.copyWith(decoration: t.done ? TextDecoration.lineThrough : null)),
              subtitle: Text([if (t.assignee.isNotEmpty) t.assignee, if (t.due != null) fmtDate(t.due!)].join(' • ')),
              secondary: IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: () => s.deleteTask(t.id)),
            ),
          ),
          gap8,
        ],
      ]),
    );
  }
}
