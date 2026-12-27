import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/sos_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../family/contacts_screen.dart';
import 'care_finder_screen.dart';
import 'first_aid_screen.dart';
import 'medical_id_screen.dart';

/// SOS (H1): one tap to call 1122, one tap to SMS the family with location and the last result.
class SosScreen extends StatefulWidget {
  const SosScreen({super.key, this.autoSms = false, this.result});
  final bool autoSms;
  final ScreeningResult? result;
  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoSms) WidgetsBinding.instance.addPostFrameCallback((_) => _sms());
  }

  Future<void> _sms() async {
    final s = context.read<AppState>();
    final p = s.activeProfile;
    final nums = s.contacts.where((c) => c.guardian).map((c) => c.phone).toList();
    if (nums.isEmpty) {
      toast(context, context.tr('no_guardians'));
      Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactsScreen()));
      return;
    }
    setState(() => _sending = true);
    final pos = await SosService.location();
    if (!mounted) return;
    final last = widget.result ??
        Module.values.map((m) => s.lastResult(m)).whereType<ScreeningResult>().fold<ScreeningResult?>(null, (a, b) => a == null || b.time.isAfter(a.time) ? b : a);
    final lastText = last == null ? null : '${context.tr(moduleIconLabel(last.module))}: ${context.tr(last.headline)} (${last.score}/100)';
    final msg = SosService.buildMessage(intro: context.tr('sos_sms_intro'), name: p?.name ?? '', pos: pos, lastText: lastText);
    await SosService.sms(nums, msg);
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final guardians = s.contacts.where((c) => c.guardian).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('sos_title'))),
      body: PageBody(maxWidth: 720, children: [
        gap8,
        Center(
          child: _PulsingButton(
            onTap: () => SosService.call(SosService.rescue),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.call_rounded, color: Colors.white, size: 46),
              const Text('1122', style: TextStyle(fontFamily: 'Poppins', color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
              Text(context.tr('rescue'), style: const TextStyle(color: Colors.white)),
            ]),
          ),
        ),
        gap24,
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.navy),
          onPressed: _sending ? null : _sms,
          icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.sms_rounded),
          label: Text(context.tr('sms_family', {'n': guardians.length})),
        ),
        gap8,
        Text(context.tr('sms_family_sub'), style: context.tt.bodySmall, textAlign: TextAlign.center),
        gap12,
        OutlinedButton.icon(onPressed: () => SosService.call(SosService.edhi), icon: const Icon(Icons.local_shipping_rounded), label: Text(context.tr('call_edhi'))),
        SectionHeader(context.tr('emergency_tools')),
        OptionGrid(minTile: 160, children: [
          _Tile(Icons.medical_information_rounded, 'first_aid', () => const FirstAidScreen(), AppColors.red),
          _Tile(Icons.badge_rounded, 'medical_id', () => const MedicalIdScreen(), AppColors.teal),
          _Tile(Icons.local_hospital_rounded, 'care_finder', () => const CareFinderScreen(), const Color(0xFF2B7FD6)),
          _Tile(Icons.contacts_rounded, 'guardians', () => const ContactsScreen(), const Color(0xFF6C4CD8)),
        ]),
        gap16,
        InfoBanner(text: context.tr('sos_note'), icon: Icons.info_outline_rounded),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.label, this.page, this.color);
  final IconData icon;
  final String label;
  final Widget Function() page;
  final Color color;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
        child: Column(children: [IconBubble(icon, color: color), gap8, Text(context.tr(label), style: context.tt.titleSmall, textAlign: TextAlign.center)]),
      );
}

class _PulsingButton extends StatefulWidget {
  const _PulsingButton({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;
  @override
  State<_PulsingButton> createState() => _PulsingButtonState();
}

class _PulsingButtonState extends State<_PulsingButton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Container(
          width: 230,
          height: 230,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.red.withValues(alpha: 0.12 * (1 - _c.value)),
          ),
          child: Transform.scale(scale: 0.92 + 0.08 * (1 - (_c.value - 0.5).abs() * 2), child: child),
        ),
        child: Material(
          color: AppColors.red,
          shape: const CircleBorder(),
          elevation: 6,
          child: InkWell(customBorder: const CircleBorder(), onTap: widget.onTap, child: SizedBox(width: 180, height: 180, child: Center(child: widget.child))),
        ),
      );
}
