import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../home/home_screen.dart';
import '../profile/profile_form.dart';
import 'care_tasks_screen.dart';
import 'contacts_screen.dart';
import 'family_tree_screen.dart';

/// Family profiles (G1): one phone, many family members. Shows who needs attention and who hasn't
/// checked in for a while (G2).
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key, this.openAdd = false});
  final bool openAdd;
  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.openAdd) WidgetsBinding.instance.addPostFrameCallback((_) => editProfile(context, null));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('family'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editProfile(context, null),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(context.tr('add_family_member')),
      ),
      body: PageBody(children: [
        OptionGrid(minTile: 170, children: [
          AppCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyTreeScreen())),
            child: Row(children: [const IconBubble(Icons.account_tree_rounded, color: Color(0xFF1F7A45)), gap12, Expanded(child: Text(context.tr('tree_title'), style: context.tt.titleSmall))]),
          ),
          AppCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactsScreen())),
            child: Row(children: [const IconBubble(Icons.shield_rounded, color: Color(0xFF6C4CD8)), gap12, Expanded(child: Text(context.tr('guardians'), style: context.tt.titleSmall))]),
          ),
          AppCard(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CareTasksScreen())),
            child: Row(children: [const IconBubble(Icons.task_alt_rounded, color: AppColors.green), gap12, Expanded(child: Text(context.tr('care_tasks'), style: context.tt.titleSmall))]),
          ),
        ]),
        SectionHeader(context.tr('family_members')),
        for (final p in s.profiles) ...[
          Builder(builder: (context) {
            final idle = s.daysSinceLastActivity(p.id);
            final last = Module.values.map((m) => s.lastResult(m, profileId: p.id)).whereType<ScreeningResult>().toList()
              ..sort((a, b) => b.triage.index.compareTo(a.triage.index));
            return AppCard(
              onTap: () {
                s.setActiveProfile(p.id);
                toast(context, context.tr('now_viewing', {'name': p.name}));
              },
              child: Row(children: [
                ProfileAvatar(profile: p, radius: 26),
                gap16,
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text(p.name, style: context.tt.titleMedium, overflow: TextOverflow.ellipsis)),
                      if (p.id == s.activeProfileId) ...[gap8, Icon(Icons.check_circle_rounded, size: 18, color: context.cs.primary)],
                    ]),
                    Text(p.isBaby ? context.tr('newborn') : '${p.age} ${context.tr('years')} • ${context.tr('rel_${p.relation}')}', style: context.tt.bodySmall),
                    if (idle >= 3 && idle < 999)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(context.tr('not_checked_in_days', {'name': p.name, 'n': idle}), style: context.tt.bodySmall?.copyWith(color: AppColors.amber)),
                      ),
                  ]),
                ),
                if (last.isNotEmpty) TriagePill(last.first.triage, score: last.first.score),
                IconButton(icon: const Icon(Icons.edit_rounded), onPressed: () => editProfile(context, p)),
              ]),
            );
          }),
          gap12,
        ],
      ]),
    );
  }
}

Future<void> editProfile(BuildContext context, Profile? p) async {
  final key = GlobalKey<ProfileFormState>();
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text(c.tr(p == null ? 'add_family_member' : 'edit_profile'), style: c.tt.titleLarge),
          gap12,
          ProfileForm(key: key, initial: p, relation: p?.relation ?? 'parent'),
          gap16,
          FilledButton(
            onPressed: () async {
              final np = key.currentState?.build_();
              if (np == null) return;
              await c.read<AppState>().saveProfile(np);
              if (c.mounted) Navigator.pop(c);
            },
            child: Text(c.tr('save')),
          ),
          if (p != null && c.read<AppState>().profiles.length > 1)
            TextButton(
              onPressed: () async {
                if (await confirm(c, c.tr('delete_profile'), c.tr('delete_profile_body'))) {
                  await c.read<AppState>().deleteProfile(p.id);
                  if (c.mounted) Navigator.pop(c);
                }
              },
              child: Text(c.tr('delete_profile'), style: const TextStyle(color: AppColors.red)),
            ),
        ]),
      ),
    ),
  );
}
