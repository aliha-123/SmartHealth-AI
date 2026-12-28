import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../widgets/dr_sehat.dart';
import '../../widgets/ui.dart';
import '../chat/chat_screen.dart';

/// Dr. Sehat help inside every check: questions people usually have at that exact step.
/// Each entry is the base of two localisation keys: `<id>_q` (question) and `<id>_a` (answer).
const Map<String, List<String>> stepHelp = {
  // diabetes
  'dm_method': ['h_dm_which_way', 'h_dm_no_meter', 'h_confidence'],
  'dm_reading': ['h_dm_fasting', 'h_dm_normal', 'h_dm_units'],
  'dm_symptoms': ['h_dm_symptoms_why', 'h_dm_tingling'],
  'dm_body': ['h_bmi', 'h_height_why'],
  // blood pressure
  'bp_prep': ['h_bp_rest', 'h_bp_tea', 'h_bp_arm'],
  'bp_read': ['h_bp_upper_lower', 'h_bp_two', 'h_bp_no_machine'],
  'bp_signs': ['h_bp_danger'],
  // anemia
  'an_method': ['h_an_what', 'h_an_cbc'],
  'an_report': ['h_an_hb', 'h_an_mcv'],
  'an_photo': ['h_an_photo_how', 'h_beta'],
  'an_symptoms': ['h_an_tea', 'h_an_food'],
  // jaundice
  'jx_who': ['h_jx_what', 'h_jx_newborn_normal'],
  'jx_baby': ['h_jx_preterm'],
  'jx_photo': ['h_jx_card', 'h_jx_light'],
  'jx_eye': ['h_jx_eye_how', 'h_beta'],
  'jx_signs': ['h_jx_danger'],
  // breathing
  're_count': ['h_re_count_how', 'h_re_baby'],
  're_oxygen': ['h_re_spo2', 'h_re_oximeter'],
  're_sounds': ['h_re_record', 'h_re_privacy'],
  're_signs': ['h_re_tb'],
};

/// Opens the help sheet for a step. Falls back to general questions if the step has none.
Future<void> showStepHelp(BuildContext context, String helpKey) {
  final ids = stepHelp[helpKey] ?? const ['h_confidence', 'h_beta'];
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _HelpSheet(ids: ids),
  ).whenComplete(TtsService.instance.stop);
}

class _HelpSheet extends StatefulWidget {
  const _HelpSheet({required this.ids});
  final List<String> ids;
  @override
  State<_HelpSheet> createState() => _HelpSheetState();
}

class _HelpSheetState extends State<_HelpSheet> {
  String? _open;

  void _toggle(String id) {
    setState(() => _open = _open == id ? null : id);
    if (_open != null) {
      TtsService.instance.speak('${context.tr('${id}_q')}. ${context.tr('${id}_a')}', context.lang);
    } else {
      TtsService.instance.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          children: [
            Row(children: [
              const AnimatedDrSehat(size: 64, wave: true),
              gap12,
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('help_title'), style: context.tt.titleLarge),
                  Text(context.tr('help_sub'), style: context.tt.bodySmall),
                ]),
              ),
            ]),
            gap16,
            for (final id in widget.ids) ...[
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _toggle(id),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Icon(Icons.help_outline_rounded, color: context.cs.primary),
                        gap12,
                        Expanded(child: Text(context.tr('${id}_q'), style: context.tt.titleSmall)),
                        Icon(_open == id ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                      ]),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        child: _open == id
                            ? Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(context.tr('${id}_a'), style: context.tt.bodyMedium),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                    ]),
                  ),
                ),
              ),
            ],
            gap8,
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatScreen()));
              },
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              label: Text(context.tr('help_ask_own')),
            ),
          ],
        ),
      ),
    );
  }
}
