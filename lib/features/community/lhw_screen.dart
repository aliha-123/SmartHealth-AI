import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';
import '../family/family_screen.dart';
import '../home/home_screen.dart';
import '../screening/screening_hub.dart';

/// Lady Health Worker mode (G4): screen a whole household or village, keep a follow-up list, and sync
/// phone-to-phone without internet (I8: share a sync file over Bluetooth / Wi-Fi Direct / Nearby Share).
class LhwScreen extends StatefulWidget {
  const LhwScreen({super.key});
  @override
  State<LhwScreen> createState() => _LhwScreenState();
}

class _LhwScreenState extends State<LhwScreen> {
  Future<void> _addHousehold(AppState s) async {
    final head = TextEditingController(), village = TextEditingController(text: s.str('lastVillage') ?? ''), phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('add_household')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: head, decoration: InputDecoration(labelText: c.tr('head_of_house'))),
          gap12,
          TextField(controller: village, decoration: InputDecoration(labelText: c.tr('village'))),
          gap12,
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: c.tr('phone'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('save'))),
        ],
      ),
    );
    if (ok == true && head.text.trim().isNotEmpty) {
      s.setStr('lastVillage', village.text.trim());
      await s.saveHousehold(Household(id: newId(), headName: head.text.trim(), village: village.text.trim(), phone: phone.text.trim(), created: DateTime.now()));
    }
  }

  /// Offline sync file: anonymous household + results summary (no names) for the supervisor's phone.
  String _syncPayload(AppState s) => jsonEncode({
        'app': 'SmartHealthAI-sync',
        'v': 1,
        'worker': s.str('workerName') ?? '',
        'exported': DateTime.now().toIso8601String(),
        'households': [
          for (final h in s.households)
            {
              'id': h.id,
              'village': h.village,
              'members': [
                for (final pid in h.memberIds)
                  if (s.profileById(pid) != null)
                    {
                      'age': s.profileById(pid)!.age,
                      'sex': s.profileById(pid)!.sexMale ? 'M' : 'F',
                      'results': [for (final r in s.resultsOf(profileId: pid)) {'m': r.module.name, 's': r.score, 't': r.triage.name, 'd': r.time.toIso8601String()}],
                    }
              ],
            }
        ],
      });

  Future<void> _import(AppState s) async {
    final data = await Clipboard.getData('text/plain');
    try {
      final j = jsonDecode(data?.text ?? '') as Map;
      if (j['app'] != 'SmartHealthAI-sync') throw const FormatException();
      final list = ((jsonDecode(s.str('syncImports') ?? '[]') as List)..add(j));
      s.setStr('syncImports', jsonEncode(list));
      if (mounted) toast(context, context.tr('sync_imported', {'n': (j['households'] as List).length}));
    } catch (_) {
      if (mounted) toast(context, context.tr('sync_invalid'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final follow = <(Profile, ScreeningResult)>[];
    for (final h in s.households) {
      for (final pid in h.memberIds) {
        final p = s.profileById(pid);
        if (p == null) continue;
        for (final m in Module.values) {
          final r = s.lastResult(m, profileId: pid);
          if (r != null && r.triage != Triage.green && r.followUpAnswer != 'yes') follow.add((p, r));
        }
      }
    }
    final screened = s.households.expand((h) => h.memberIds).where((id) => s.resultsOf(profileId: id).isNotEmpty).length;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('lhw_mode'))),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _addHousehold(s), icon: const Icon(Icons.add_home_rounded), label: Text(context.tr('add_household'))),
      body: PageBody(children: [
        OptionGrid(minTile: 160, children: [
          MetricTile(icon: Icons.home_rounded, label: context.tr('households'), value: '${s.households.length}', color: const Color(0xFFD69E2E)),
          MetricTile(icon: Icons.people_rounded, label: context.tr('people_screened'), value: '$screened', color: AppColors.teal),
          MetricTile(icon: Icons.assignment_late_rounded, label: context.tr('follow_up_needed'), value: '${follow.length}', color: AppColors.red),
        ]),
        if (follow.isNotEmpty) ...[
          SectionHeader(context.tr('follow_up_list')),
          for (final (p, r) in follow)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                padding: const EdgeInsets.all(12),
                onTap: () {
                  s.setActiveProfile(p.id);
                  openScreening(context, r.module);
                },
                child: Row(children: [
                  ProfileAvatar(profile: p),
                  gap12,
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.name, style: context.tt.titleSmall), Text('${context.tr(moduleIconLabel(r.module))} • ${fmtDate(r.time)}', style: context.tt.bodySmall)])),
                  TriagePill(r.triage, score: r.score),
                ]),
              ),
            ),
        ],
        SectionHeader(context.tr('households')),
        if (s.households.isEmpty) EmptyState(icon: Icons.home_work_rounded, title: context.tr('no_households'), body: context.tr('no_households_body')),
        for (final h in s.households.reversed) ...[
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const IconBubble(Icons.home_rounded, color: Color(0xFFD69E2E)),
                gap12,
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(h.headName, style: context.tt.titleSmall), Text('${h.village} • ${h.memberIds.length} ${context.tr('members')}', style: context.tt.bodySmall)])),
                TextButton.icon(
                  onPressed: () async {
                    final before = s.profiles.map((e) => e.id).toSet();
                    await editProfile(context, null);
                    final added = s.profiles.where((p) => !before.contains(p.id)).toList();
                    if (added.isNotEmpty) {
                      h.memberIds = [...h.memberIds, ...added.map((e) => e.id)];
                      await s.saveHousehold(h);
                    }
                  },
                  icon: const Icon(Icons.person_add_alt_rounded),
                  label: Text(context.tr('add_member')),
                ),
              ]),
              if (h.memberIds.isNotEmpty) ...[
                gap8,
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final pid in h.memberIds)
                    if (s.profileById(pid) != null)
                      ActionChip(
                        avatar: ProfileAvatar(profile: s.profileById(pid)!, radius: 12),
                        label: Text(s.profileById(pid)!.name),
                        onPressed: () {
                          s.setActiveProfile(pid);
                          toast(context, context.tr('now_viewing', {'name': s.profileById(pid)!.name}));
                          Navigator.pop(context);
                        },
                      ),
                ]),
              ],
            ]),
          ),
          gap8,
        ],
        SectionHeader(context.tr('village_sync'), subtitle: context.tr('village_sync_sub')),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: () => SharePlus.instance.share(ShareParams(text: _syncPayload(s), subject: 'SmartHealth AI sync')), icon: const Icon(Icons.upload_rounded), label: Text(context.tr('send_sync')))),
          gap12,
          Expanded(child: OutlinedButton.icon(onPressed: () => _import(s), icon: const Icon(Icons.download_rounded), label: Text(context.tr('receive_sync')))),
        ]),
        gap8,
        Text(context.tr('sync_howto'), style: context.tt.bodySmall),
      ]),
    );
  }
}
