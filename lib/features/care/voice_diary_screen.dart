import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/media_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/insights.dart';
import '../../widgets/ui.dart';

/// Voice health diary (D8): speak how you feel; saved on the timeline for the doctor. Recordings stay on the phone.
class VoiceDiaryScreen extends StatefulWidget {
  const VoiceDiaryScreen({super.key});
  @override
  State<VoiceDiaryScreen> createState() => _VoiceDiaryScreenState();
}

class _VoiceDiaryScreenState extends State<VoiceDiaryScreen> {
  bool _rec = false;
  DateTime? _started;
  final _player = AudioPlayer();

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final s = context.read<AppState>();
    if (!_rec) {
      if (kIsWeb) {
        toast(context, context.tr('phone_only'));
        return;
      }
      final dir = await getApplicationDocumentsDirectory();
      final path = '${dir.path}/diary_${DateTime.now().millisecondsSinceEpoch}.m4a';
      final ok = await MediaService.instance.startVoiceNote(path);
      if (!ok) {
        if (mounted) toast(context, context.tr('mic_failed'), error: true);
        return;
      }
      setState(() {
        _rec = true;
        _started = DateTime.now();
      });
    } else {
      final path = await MediaService.instance.stop();
      final secs = DateTime.now().difference(_started!).inSeconds;
      setState(() => _rec = false);
      if (path != null) {
        await s.addDiary(DiaryEntry(id: newId(), profileId: s.activeProfileId!, time: DateTime.now(), kind: 'voice', data: {'path': path, 'seconds': secs}));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final notes = s.diaryOf('voice').reversed.toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('voice_diary'))),
      body: PageBody(maxWidth: 720, children: [
        GuideBubble(text: context.tr('voice_diary_guide')),
        gap24,
        Center(
          child: GestureDetector(
            onTap: _toggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: _rec ? 150 : 130,
              height: _rec ? 150 : 130,
              decoration: BoxDecoration(shape: BoxShape.circle, color: _rec ? AppColors.red : context.cs.primary, boxShadow: [
                BoxShadow(color: (_rec ? AppColors.red : context.cs.primary).withValues(alpha: 0.35), blurRadius: 30),
              ]),
              child: Icon(_rec ? Icons.stop_rounded : Icons.mic_rounded, color: Colors.white, size: 60),
            ),
          ),
        ),
        gap12,
        Text(context.tr(_rec ? 'recording_tap_stop' : 'tap_to_speak'), textAlign: TextAlign.center, style: context.tt.titleSmall),
        SectionHeader(context.tr('my_notes')),
        if (notes.isEmpty) Text(context.tr('no_notes'), style: context.tt.bodySmall),
        for (final n in notes) ...[
          AppCard(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              IconButton.filledTonal(icon: const Icon(Icons.play_arrow_rounded), onPressed: () => _player.play(DeviceFileSource(n.data['path'] as String))),
              gap12,
              Expanded(child: Text('${fmtDate(n.time)} ${fmtTime(n.time)} • ${n.data['seconds']}s', style: context.tt.titleSmall)),
              IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: () => s.deleteDiary(n.id)),
            ]),
          ),
          gap8,
        ],
      ]),
    );
  }
}
