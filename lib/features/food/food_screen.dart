import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import 'food_data.dart';

/// Local meal plans (E1) for sugar, BP and anemia (E2), budget mode (E3) and talk-to-log meals (E4).
class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key, this.focus});
  final Module? focus;
  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  late String _plan = switch (widget.focus) { Module.bp => 'bp', Module.anemia => 'anemia', _ => 'diabetes' };
  bool _budget = false;
  int _dayOffset = 0;

  List<String> _slot(String slot) {
    final opts = planTemplates[_plan]![slot]!;
    final day = (DateTime.now().weekday + _dayOffset) % opts.length;
    var ids = opts[day];
    if (_budget) ids = ids.map((e) => budgetSwaps[e] ?? e).toList();
    return ids;
  }

  @override
  Widget build(BuildContext context) {
    final limit = foods.where((f) => f.tags.contains(_plan == 'bp' ? 'bp-' : (_plan == 'diabetes' ? 'dm-' : 'xx'))).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('meal_plans'))),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _talkToLog(context), icon: const Icon(Icons.mic_rounded), label: Text(context.tr('talk_to_log'))),
      body: PageBody(children: [
        Segmented<String>(
          values: const ['diabetes', 'bp', 'anemia'],
          labels: [context.tr('plan_diabetes'), context.tr('plan_bp'), context.tr('plan_anemia')],
          value: _plan,
          onChanged: (v) => setState(() => _plan = v),
        ),
        gap12,
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _budget,
          onChanged: (v) => setState(() => _budget = v),
          title: Text(context.tr('budget_mode')),
          subtitle: Text(context.tr('budget_mode_sub')),
          secondary: const Icon(Icons.savings_rounded),
        ),
        gap8,
        const _PlateCard(),
        SectionHeader(context.tr('todays_plan'), action: context.tr('another_day'), onAction: () => setState(() => _dayOffset++)),
        OptionGrid(minTile: 260, children: [
          for (final slot in ['breakfast', 'lunch', 'snack', 'dinner'])
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  IconBubble(
                      switch (slot) { 'breakfast' => Icons.free_breakfast_rounded, 'lunch' => Icons.lunch_dining_rounded, 'snack' => Icons.apple_rounded, _ => Icons.dinner_dining_rounded },
                      color: AppColors.green,
                      size: 38),
                  gap12,
                  Text(context.tr('meal_$slot'), style: context.tt.titleMedium),
                ]),
                gap8,
                for (final id in _slot(slot))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      const Icon(Icons.circle, size: 7, color: AppColors.green),
                      gap8,
                      Expanded(child: Text(context.tr('food_$id'), style: context.tt.bodyLarge)),
                      Text('1 ${context.tr(foodById(id)!.portion)}', style: context.tt.labelMedium),
                    ]),
                  ),
              ]),
            ),
        ]),
        if (_plan == 'anemia') ...[gap12, InfoBanner(text: context.tr('iron_tip_tea'), icon: Icons.emoji_food_beverage_rounded, color: AppColors.amber), gap8, InfoBanner(text: context.tr('iron_tip_vitc'), icon: Icons.local_florist_rounded, color: AppColors.green)],
        if (limit.isNotEmpty) ...[
          SectionHeader(context.tr('limit_these')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in limit) Chip(avatar: const Icon(Icons.remove_circle_outline, size: 18, color: AppColors.red), label: Text(context.tr('food_${f.id}'))),
          ]),
        ],
        gap16,
        InfoBanner(text: context.tr('food_disclaimer'), icon: Icons.info_outline_rounded),
      ]),
    );
  }

  Future<void> _talkToLog(BuildContext context) async {
    final s = context.read<AppState>();
    final stt = SpeechToText();
    var text = '';
    var listening = false;
    final ok = !kIsWeb && await stt.initialize();
    if (!context.mounted) return;
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) {
        final manual = TextEditingController();
        return StatefulBuilder(builder: (c, set) => Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(c.tr('talk_to_log'), style: c.tt.titleLarge),
                gap8,
                Text(c.tr('talk_to_log_hint'), style: c.tt.bodySmall),
                gap16,
                if (ok)
                  Center(
                    child: IconButton.filled(
                      iconSize: 44,
                      style: IconButton.styleFrom(backgroundColor: listening ? AppColors.red : null, padding: const EdgeInsets.all(22)),
                      onPressed: () async {
                        if (listening) {
                          await stt.stop();
                          set(() => listening = false);
                        } else {
                          set(() => listening = true);
                          await stt.listen(
                            localeId: c.lang == 'en' ? 'en_US' : 'ur_PK',
                            onResult: (r) => set(() => text = r.recognizedWords),
                          );
                        }
                      },
                      icon: Icon(listening ? Icons.stop_rounded : Icons.mic_rounded),
                    ),
                  ),
                if (text.isNotEmpty) ...[gap12, Text('"$text"', textAlign: TextAlign.center, style: c.tt.titleMedium)],
                gap12,
                TextField(controller: manual, decoration: InputDecoration(labelText: c.tr('or_type_meal'), hintText: c.tr('talk_to_log_example'))),
                gap16,
                FilledButton(onPressed: () => Navigator.pop(c, text.isNotEmpty ? text : manual.text), child: Text(c.tr('save'))),
              ]),
            ));
      },
    );
    await stt.stop();
    if (result == null || result.trim().isEmpty || !context.mounted) return;
    final parsed = parseMeal(result);
    await s.addDiary(DiaryEntry(id: newId(), profileId: s.activeProfileId!, time: DateTime.now(), kind: 'meal', data: {
      'text': result,
      'items': parsed.map((e) => {'id': e.$1, 'qty': e.$2}).toList(),
      'sweet': parsed.any((e) => foodById(e.$1)!.tags.contains('sweet')),
    }));
    if (context.mounted) {
      toast(context, parsed.isEmpty ? context.tr('meal_saved_text') : '${context.tr('meal_saved')}: ${parsed.map((e) => '${e.$2 == e.$2.roundToDouble() ? e.$2.round() : e.$2} ${context.tr('food_${e.$1}')}').join(', ')}');
    }
  }
}

/// Finds foods and amounts in a spoken / typed sentence ("I ate two rotis and daal", "do roti aur daal").
List<(String, double)> parseMeal(String text) {
  final words = text.toLowerCase().replaceAll(RegExp(r'[,.!?،۔]'), ' ').split(RegExp(r'\s+'));
  final out = <(String, double)>[];
  for (var i = 0; i < words.length; i++) {
    for (final f in foods) {
      if (f.words.any((w) => words[i].startsWith(w.toLowerCase()))) {
        var qty = 1.0;
        if (i > 0) {
          final prev = words[i - 1];
          qty = (numberWords[prev] ?? double.tryParse(prev) ?? 1).toDouble();
        }
        out.add((f.id, qty));
        break;
      }
    }
  }
  return out;
}

/// The plate method: half vegetables, a quarter protein, a quarter roti/rice.
class _PlateCard extends StatelessWidget {
  const _PlateCard();
  @override
  Widget build(BuildContext context) => AppCard(
        child: Row(children: [
          SizedBox(width: 110, height: 110, child: CustomPaint(painter: _PlatePainter())),
          gap16,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('plate_title'), style: context.tt.titleMedium),
              gap4,
              _legend(context, const Color(0xFF38A169), 'plate_veg'),
              _legend(context, const Color(0xFFDD6B20), 'plate_protein'),
              _legend(context, const Color(0xFFD69E2E), 'plate_roti'),
            ]),
          ),
        ]),
      );
  Widget _legend(BuildContext context, Color c, String k) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [Container(width: 12, height: 12, decoration: BoxDecoration(color: c, shape: BoxShape.circle)), gap8, Expanded(child: Text(context.tr(k), style: context.tt.bodyMedium))]),
      );
}

class _PlatePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromLTWH(0, 0, s.width, s.height);
    canvas.drawOval(r, Paint()..color = const Color(0xFFE2E8F0));
    final inner = r.deflate(8);
    canvas.drawArc(inner, -1.5708, 3.14159, true, Paint()..color = const Color(0xFF38A169));
    canvas.drawArc(inner, 1.5708, 1.5708, true, Paint()..color = const Color(0xFFDD6B20));
    canvas.drawArc(inner, 3.14159, 1.5708, true, Paint()..color = const Color(0xFFD69E2E));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
