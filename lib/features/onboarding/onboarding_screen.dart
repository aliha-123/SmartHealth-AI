import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/devices/health_service.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../profile/profile_form.dart';
import '../shell/app_shell.dart';

/// First run: language -> welcome -> privacy -> your profile -> devices.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  bool _agree = false;
  final _form = GlobalKey<ProfileFormState>();

  void _next() => setState(() => _step++);

  Future<void> _finish() async {
    final s = context.read<AppState>();
    s.onboarded = true;
    await NotificationService.instance.requestPermission();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const AppShell()));
  }

  @override
  Widget build(BuildContext context) {
    final steps = [_language(), _welcome(), _privacy(), _profile(), _devices()];
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(children: [
                  const AppLogo(size: 34),
                  gap12,
                  Text('SmartHealth AI', style: context.tt.titleMedium?.copyWith(fontFamily: 'Poppins')),
                  const Spacer(),
                  for (var i = 0; i < steps.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: i == _step ? 20 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                          color: i <= _step ? context.cs.primary : context.cs.outline, borderRadius: BorderRadius.circular(4)),
                    ),
                ]),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  child: KeyedSubtree(key: ValueKey(_step), child: steps[_step]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _pad(List<Widget> children, {required Widget button, Widget? secondary}) => Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(22, 18, 22, 18), children: children)),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(children: [SizedBox(width: double.infinity, child: button), if (secondary != null) secondary]),
        ),
      ]);

  Widget _language() {
    final s = context.watch<AppState>();
    return _pad([
      gap24,
      const Center(child: DrSehat(size: 120)),
      gap16,
      Text('زبان منتخب کریں  •  Choose language', textAlign: TextAlign.center, style: context.tt.headlineSmall),
      gap24,
      for (final code in L10n.languages)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            onTap: () {
              s.localeCode = code;
              TtsService.instance.speak(L10n.tr(code, 'lang_hello'), code);
            },
            border: s.localeCode == code ? context.cs.primary : null,
            child: Row(children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: context.cs.primaryContainer,
                child: Text(code == 'en' ? 'En' : (code == 'ur' ? 'ار' : 'ہن'),
                    style: TextStyle(fontFamily: AppTheme.fontFor(code), color: context.cs.primary, fontWeight: FontWeight.w700)),
              ),
              gap16,
              Expanded(
                child: Text(L10n.names[code]!,
                    style: TextStyle(fontFamily: AppTheme.fontFor(code), fontSize: 20, fontWeight: FontWeight.w600, height: 1.8)),
              ),
              if (s.localeCode == code) Icon(Icons.check_circle_rounded, color: context.cs.primary, size: 28),
            ]),
          ),
        ),
    ], button: FilledButton(onPressed: _next, child: Text(context.tr('continue'))));
  }

  Widget _welcome() {
    final items = [
      (Icons.health_and_safety_rounded, 'ob_point_screen'),
      (Icons.wifi_off_rounded, 'ob_point_offline'),
      (Icons.watch_rounded, 'ob_point_devices'),
      (Icons.family_restroom_rounded, 'ob_point_family'),
    ];
    return _pad([
      // Dr. Sehat with AI effects: waving, a glowing AI scan ring and the 5 health checks orbiting him
      const Center(child: AnimatedDrSehat(size: 130, wave: true, aiEffects: true)),
      gap8,
      _SlideIn(delay: 0, child: _SpeechCard(text: context.tr('ob_welcome_guide'))),
      gap16,
      _SlideIn(delay: 1, child: Text(context.tr('ob_welcome_title'), style: context.tt.headlineMedium, textAlign: TextAlign.center)),
      gap8,
      _SlideIn(
          delay: 2,
          child: Text(context.tr('ob_welcome_body'),
              textAlign: TextAlign.center, style: context.tt.bodyLarge?.copyWith(color: context.cs.onSurfaceVariant))),
      gap24,
      for (var i = 0; i < items.length; i++)
        _SlideIn(
          delay: 3 + i,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(children: [IconBubble(items[i].$1), gap16, Expanded(child: Text(context.tr(items[i].$2), style: context.tt.titleSmall))]),
          ),
        ),
    ], button: FilledButton(onPressed: _next, child: Text(context.tr('continue'))));
  }

  Widget _privacy() => _pad([
        gap16,
        const Center(child: IconBubble(Icons.lock_rounded, size: 84)),
        gap24,
        Text(context.tr('ob_privacy_title'), style: context.tt.headlineSmall, textAlign: TextAlign.center),
        gap16,
        InfoBanner(text: context.tr('ob_privacy_body'), icon: Icons.phone_android_rounded),
        gap12,
        InfoBanner(text: context.tr('disclaimer'), icon: Icons.medical_information_outlined, color: AppColors.amber),
        gap16,
        CheckboxListTile(
          value: _agree,
          onChanged: (v) => setState(() => _agree = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(context.tr('ob_agree')),
        ),
      ], button: FilledButton(onPressed: _agree ? _next : null, child: Text(context.tr('i_agree'))));

  Widget _profile() => _pad([
        Text(context.tr('ob_profile_title'), style: context.tt.headlineSmall),
        gap4,
        Text(context.tr('ob_profile_body'), style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
        gap16,
        ProfileForm(key: _form, relation: 'self'),
      ],
          button: FilledButton(
            onPressed: () async {
              final p = _form.currentState?.build_();
              if (p == null) return;
              final s = context.read<AppState>();
              await s.saveProfile(p);
              s.setActiveProfile(p.id);
              _next();
            },
            child: Text(context.tr('save_continue')),
          ));

  Widget _devices() => _pad([
        gap16,
        Text(context.tr('ob_devices_title'), style: context.tt.headlineSmall),
        gap8,
        Text(context.tr('ob_devices_body'), style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
        gap24,
        AppCard(
          onTap: () async {
            final ok = await HealthService.instance.connect();
            if (!mounted) return;
            toast(context, context.tr(ok ? 'watch_connected' : 'watch_not_connected'));
          },
          child: Row(children: [
            const IconBubble(Icons.watch_rounded, color: Color(0xFF2B7FD6)),
            gap16,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('connect_watch'), style: context.tt.titleSmall),
                Text(context.tr('connect_watch_sub'), style: context.tt.bodySmall),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
        gap12,
        AppCard(
          child: Row(children: [
            const IconBubble(Icons.bluetooth_rounded, color: Color(0xFF6C4CD8)),
            gap16,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('ble_devices'), style: context.tt.titleSmall),
                Text(context.tr('ble_devices_sub'), style: context.tt.bodySmall),
              ]),
            ),
          ]),
        ),
        gap16,
        InfoBanner(text: context.tr('works_without_devices'), icon: Icons.check_circle_outline_rounded, color: AppColors.green),
      ],
          button: FilledButton(onPressed: _finish, child: Text(context.tr('start_using'))),
          secondary: TextButton(
              onPressed: () async {
                await context.read<AppState>().loadDemoData();
                await _finish();
              },
              child: Text(context.tr('start_with_demo'))));
}

/// Fades and slides a child in, one after another ([delay] = its place in the order).
class _SlideIn extends StatelessWidget {
  const _SlideIn({required this.delay, required this.child});
  final int delay;
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 450 + delay * 160),
        curve: Interval((delay * 160) / (450 + delay * 160), 1, curve: Curves.easeOutCubic),
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: c)),
        child: child,
      );
}

/// Dr. Sehat's greeting with a speaker button (the mouth moves while it is read aloud).
class _SpeechCard extends StatelessWidget {
  const _SpeechCard({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(color: context.cs.primaryContainer, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Expanded(child: Text(text, style: context.tt.bodyLarge?.copyWith(color: context.cs.onPrimaryContainer))),
          SpeakButton(text, small: true),
        ]),
      );
}
