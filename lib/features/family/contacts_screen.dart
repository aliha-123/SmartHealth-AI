import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/sos_service.dart';
import '../../widgets/ui.dart';

/// Family / overseas guardians (G2): receive an SMS on danger readings and when someone hasn't checked in
/// for 3 days. Uses the phone's SMS app (no automated WhatsApp, as advised).
class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key});

  Future<void> _edit(BuildContext context, Contact? c) async {
    final name = TextEditingController(text: c?.name), phone = TextEditingController(text: c?.phone), rel = TextEditingController(text: c?.relation);
    var guardian = c?.guardian ?? true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(d.tr(c == null ? 'add_guardian' : 'edit')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: d.tr('name'))),
            gap12,
            TextField(controller: phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: d.tr('phone'), hintText: '03xx xxxxxxx / +44 …')),
            gap12,
            TextField(controller: rel, decoration: InputDecoration(labelText: d.tr('relation'))),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: guardian, onChanged: (v) => set(() => guardian = v), title: Text(d.tr('gets_alerts'))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(d.tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(d.tr('save'))),
          ],
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty && phone.text.trim().isNotEmpty && context.mounted) {
      await context.read<AppState>().saveContact(Contact(
          id: c?.id ?? newId(), name: name.text.trim(), phone: phone.text.trim(), relation: rel.text.trim(), guardian: guardian));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final idle = s.profiles.where((p) => s.daysSinceLastActivity(p.id) >= 3 && s.daysSinceLastActivity(p.id) < 999).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('guardians'))),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(context, null), icon: const Icon(Icons.add), label: Text(context.tr('add_guardian'))),
      body: PageBody(maxWidth: 760, children: [
        InfoBanner(text: context.tr('guardians_explain'), icon: Icons.shield_outlined),
        gap12,
        for (final p in idle) ...[
          AppCard(
            child: Row(children: [
              const IconBubble(Icons.notifications_active_rounded, color: Color(0xFFB7791F)),
              gap12,
              Expanded(child: Text(context.tr('not_checked_in_days', {'name': p.name, 'n': s.daysSinceLastActivity(p.id)}), style: context.tt.titleSmall)),
              TextButton(
                onPressed: () => SosService.sms(s.contacts.where((c) => c.guardian).map((c) => c.phone).toList(),
                    context.tr('checkin_alert_sms', {'name': p.name, 'n': s.daysSinceLastActivity(p.id)})),
                child: Text(context.tr('notify')),
              ),
            ]),
          ),
          gap12,
        ],
        if (s.contacts.isEmpty) EmptyState(icon: Icons.contacts_rounded, title: context.tr('no_guardians'), body: context.tr('no_guardians_body')),
        for (final c in s.contacts) ...[
          AppCard(
            onTap: () => _edit(context, c),
            child: Row(children: [
              CircleAvatar(child: Text(c.name.characters.first.toUpperCase())),
              gap12,
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, style: context.tt.titleSmall),
                  Text('${c.phone}${c.relation.isEmpty ? '' : ' • ${c.relation}'}', style: context.tt.bodySmall, textDirection: TextDirection.ltr),
                ]),
              ),
              if (c.guardian) Icon(Icons.shield_rounded, color: context.cs.primary),
              IconButton(icon: const Icon(Icons.call_rounded), onPressed: () => SosService.call(c.phone)),
              IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: () => s.deleteContact(c.id)),
            ]),
          ),
          gap8,
        ],
      ]),
    );
  }
}
