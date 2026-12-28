import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import 'family_screen.dart';

/// Worst latest result of a person across the five modules (null = never checked).
ScreeningResult? worstLatest(AppState s, String pid) {
  ScreeningResult? w;
  for (final m in Module.values.where((m) => m != Module.checkin)) {
    final r = s.lastResult(m, profileId: pid);
    if (r == null) continue;
    if (w == null || r.triage.index > w.triage.index || (r.triage == w.triage && r.score > w.score)) w = r;
  }
  return w;
}

/// Family health tree: parents on top, me and my husband / wife in the middle, children below.
/// Each person is a leaf coloured by their latest check, and the tree points out conditions that
/// run in the family, so relatives know who should be checked next.
class FamilyTreeScreen extends StatelessWidget {
  const FamilyTreeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final rows = <List<Profile>>[
      s.profiles.where((p) => p.relation == 'parent').toList(),
      s.profiles.where((p) => p.relation == 'self' || p.relation == 'spouse' || p.relation == 'other').toList(),
      s.profiles.where((p) => p.relation == 'child').toList(),
    ];
    // patterns across the family
    int count(Module m) => s.profiles.where((p) {
          final r = s.lastResult(m, profileId: p.id);
          return r != null && r.triage != Triage.green;
        }).length;
    final dm = count(Module.diabetes);
    final bp = count(Module.bp);
    final an = count(Module.anemia);
    final unchecked = s.profiles.where((p) => !p.isBaby && p.age >= 30 && worstLatest(s, p.id) == null).toList();

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('tree_title'))),
      body: PageBody(maxWidth: 820, children: [
        Text(context.tr('tree_sub'), style: context.tt.bodyMedium),
        gap16,
        AppCard(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
          child: _Tree(rows: rows),
        ),
        gap12,
        Wrap(spacing: 14, runSpacing: 6, children: [
          _Legend(AppColors.green, context.tr('tree_ok')),
          _Legend(AppColors.amber, context.tr('tree_watch')),
          _Legend(AppColors.red, context.tr('tree_urgent')),
          _Legend(const Color(0xFFB0BEC5), context.tr('tree_not_checked')),
        ]),
        gap16,
        if (dm >= 2) ...[InfoBanner(text: context.tr('tree_runs_dm', {'n': dm}), icon: Icons.water_drop_rounded, color: AppColors.amber), gap8],
        if (bp >= 2) ...[InfoBanner(text: context.tr('tree_runs_bp', {'n': bp}), icon: Icons.speed_rounded, color: AppColors.amber), gap8],
        if (an >= 2) ...[InfoBanner(text: context.tr('tree_runs_an', {'n': an}), icon: Icons.bloodtype_rounded, color: AppColors.amber), gap8],
        if (unchecked.isNotEmpty)
          InfoBanner(text: context.tr('tree_check_next', {'names': unchecked.map((p) => p.name).join(', ')}), icon: Icons.person_search_rounded),
        gap16,
        OutlinedButton.icon(
          onPressed: () => editProfile(context, null),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: Text(context.tr('tree_add')),
        ),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.c, this.t);
  final Color c;
  final String t;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(t, style: context.tt.labelMedium),
      ]);
}

class _Tree extends StatelessWidget {
  const _Tree({required this.rows});
  final List<List<Profile>> rows;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _TrunkPainter(levels: rows.where((r) => r.isNotEmpty).length),
      child: Column(children: [
        for (final r in rows)
          if (r.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 14, children: [for (final p in r) _Leaf(profile: p)]),
            ),
      ]),
    );
  }
}

class _Leaf extends StatefulWidget {
  const _Leaf({required this.profile});
  final Profile profile;
  @override
  State<_Leaf> createState() => _LeafState();
}

class _LeafState extends State<_Leaf> with SingleTickerProviderStateMixin {
  late final AnimationController _sway = AnimationController(vsync: this, duration: Duration(milliseconds: 2400 + widget.profile.name.length * 97))..repeat(reverse: true);

  @override
  void dispose() {
    _sway.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = widget.profile;
    final w = worstLatest(s, p.id);
    final col = w == null ? const Color(0xFFB0BEC5) : AppColors.risk(w.triage, w.score);
    final word = w == null ? 'tree_not_checked' : (w.triage == Triage.red ? 'tree_urgent' : (col == AppColors.green ? 'tree_ok' : 'tree_watch'));
    return GestureDetector(
      onTap: () {
        s.setActiveProfile(p.id);
        toast(context, context.tr('tree_switched', {'name': p.name}));
      },
      child: AnimatedBuilder(
        animation: _sway,
        builder: (_, child) => Transform.rotate(angle: (_sway.value - 0.5) * 0.06, child: child),
        child: SizedBox(
          width: 104,
          child: Column(children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: col.withValues(alpha: 0.18),
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(40), bottomRight: Radius.circular(40), topRight: Radius.circular(10), bottomLeft: Radius.circular(10)),
                border: Border.all(color: col, width: 3),
              ),
              alignment: Alignment.center,
              child: Text(p.name.isEmpty ? '?' : p.name.characters.first.toUpperCase(), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: col)),
            ),
            gap4,
            Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.labelLarge),
            Text(p.isBaby ? context.tr('newborn') : '${p.age} • ${context.tr('rel_${p.relation}')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.labelSmall),
            Text(context.tr(word), style: context.tt.labelSmall?.copyWith(color: col, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}

/// Brown trunk and branches behind the leaves.
class _TrunkPainter extends CustomPainter {
  _TrunkPainter({required this.levels});
  final int levels;
  @override
  void paint(Canvas canvas, Size s) {
    final bark = Paint()
      ..color = const Color(0xFF8D6E63).withValues(alpha: 0.35)
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    final cx = s.width / 2;
    canvas.drawLine(Offset(cx, 30), Offset(cx, s.height - 6), bark);
    final thin = Paint()
      ..color = const Color(0xFF8D6E63).withValues(alpha: 0.25)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < math.max(1, levels); i++) {
      final y = 46 + i * (s.height - 60) / math.max(1, levels);
      canvas.drawLine(Offset(cx, y + 20), Offset(cx - s.width * 0.3, y), thin);
      canvas.drawLine(Offset(cx, y + 20), Offset(cx + s.width * 0.3, y), thin);
    }
  }

  @override
  bool shouldRepaint(covariant _TrunkPainter o) => o.levels != levels;
}
