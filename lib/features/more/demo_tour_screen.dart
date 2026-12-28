import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../care/medicine_box_screen.dart';
import '../family/family_tree_screen.dart';
import '../fun/body_explainer_screen.dart';
import '../fun/future_you_screen.dart';
import '../fun/monthly_story_screen.dart';
import '../fun/myth_game_screen.dart';
import '../screening/screening_hub.dart';
import '../tests/camera_pulse_screen.dart';
import '../voice/voice_checkup_screen.dart';

class TourStep {
  const TourStep(this.icon, this.color, this.key, [this.open]);
  final IconData icon;
  final Color color;
  final String key;
  final void Function(BuildContext context)? open;
}

void _push(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));

final tourSteps = <TourStep>[
  const TourStep(Icons.waving_hand_rounded, AppColors.teal, 'tour_welcome'),
  TourStep(Icons.water_drop_rounded, AppColors.module[Module.diabetes]!, 'tour_screen', (c) => openScreening(c, Module.diabetes)),
  TourStep(Icons.mic_rounded, const Color(0xFF6C4CD8), 'tour_voice', (c) => _push(c, const VoiceCheckupScreen())),
  TourStep(Icons.favorite_rounded, const Color(0xFFE0565B), 'tour_pulse', (c) => _push(c, const CameraPulseScreen())),
  TourStep(Icons.elderly_rounded, const Color(0xFF2B7BB9), 'tour_future', (c) => _push(c, const FutureYouScreen())),
  TourStep(Icons.accessibility_new_rounded, const Color(0xFF00897B), 'tour_body', (c) => _push(c, const BodyExplainerScreen())),
  TourStep(Icons.medication_rounded, const Color(0xFF1F7A45), 'tour_medbox', (c) => _push(c, const MedicineBoxScreen())),
  TourStep(Icons.account_tree_rounded, const Color(0xFF8D6E63), 'tour_tree', (c) => _push(c, const FamilyTreeScreen())),
  TourStep(Icons.quiz_rounded, const Color(0xFFC2185B), 'tour_games', (c) => _push(c, const MythGameScreen())),
  TourStep(Icons.auto_stories_rounded, const Color(0xFFF6A821), 'tour_story', (c) => _push(c, const MonthlyStoryScreen())),
  const TourStep(Icons.wifi_off_rounded, AppColors.teal, 'tour_offline'),
];

/// Guided demo tour for panels, health workers and new users: Dr. Sehat introduces the main
/// features one by one and each card has a "Try it" button that opens the real screen.
class DemoTourScreen extends StatefulWidget {
  const DemoTourScreen({super.key});
  @override
  State<DemoTourScreen> createState() => _DemoTourScreenState();
}

class _DemoTourScreenState extends State<DemoTourScreen> {
  final _pc = PageController();
  int _i = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _say());
  }

  void _say() {
    if (!mounted) return;
    final k = tourSteps[_i].key;
    TtsService.instance.speak('${context.tr('${k}_t')}. ${context.tr('${k}_b')}', context.lang);
  }

  @override
  void dispose() {
    _pc.dispose();
    TtsService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final last = _i == tourSteps.length - 1;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('tour_title')), actions: [
        TextButton(onPressed: () => Navigator.maybePop(context), child: Text(context.tr('tour_skip'))),
      ]),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(children: [
              Text(context.tr('step_of', {'n': _i + 1, 't': tourSteps.length}), style: context.tt.labelLarge),
              gap12,
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: (_i + 1) / tourSteps.length, minHeight: 8),
                ),
              ),
            ]),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pc,
              itemCount: tourSteps.length,
              onPageChanged: (i) {
                setState(() => _i = i);
                _say();
              },
              itemBuilder: (context, i) {
                final st = tourSteps[i];
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(children: [
                        Stack(clipBehavior: Clip.none, children: [
                          Container(
                            width: 150,
                            height: 150,
                            decoration: BoxDecoration(color: st.color.withValues(alpha: 0.14), shape: BoxShape.circle),
                            child: Icon(st.icon, size: 72, color: st.color),
                          ),
                          const Positioned(right: -36, bottom: -10, child: DrSehat(size: 70, wave: true)),
                        ]),
                        gap24,
                        Text(context.tr('${st.key}_t'), textAlign: TextAlign.center, style: context.tt.headlineSmall),
                        gap12,
                        Text(context.tr('${st.key}_b'), textAlign: TextAlign.center, style: context.tt.bodyLarge),
                        gap24,
                        if (st.open != null)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(200, 52)),
                            onPressed: () {
                              TtsService.instance.stop();
                              st.open!(context);
                            },
                            icon: const Icon(Icons.touch_app_rounded),
                            label: Text(context.tr('tour_try')),
                          ),
                        if (i == 0 && s.results.isEmpty) ...[
                          gap12,
                          TextButton.icon(
                            onPressed: () async {
                              await s.loadDemoData();
                              if (context.mounted) toast(context, context.tr('demo_loaded'));
                            },
                            icon: const Icon(Icons.auto_graph_rounded),
                            label: Text(context.tr('load_demo')),
                          ),
                        ],
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(children: [
              if (_i > 0)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(110, 52)),
                  onPressed: () => _pc.previousPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOut),
                  child: Text(context.tr('back')),
                ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(150, 52)),
                onPressed: last ? () => Navigator.maybePop(context) : () => _pc.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOut),
                child: Text(context.tr(last ? 'tour_done' : 'next')),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
