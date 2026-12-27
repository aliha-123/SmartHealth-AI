import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../onboarding/onboarding_screen.dart';

/// Privacy-first on-device AI (B16): everything stays on the phone; export or delete any time.
/// Optional data donation (B17) is shown but switched off until ethics approval.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('privacy_data'))),
      body: PageBody(maxWidth: 760, children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const IconBubble(Icons.phone_android_rounded, color: AppColors.green, size: 56),
            gap12,
            Text(context.tr('privacy_title'), style: context.tt.titleLarge),
            gap8,
            for (final k in ['privacy_p1', 'privacy_p2', 'privacy_p3', 'privacy_p4'])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.check_rounded, color: AppColors.green, size: 20), gap8, Expanded(child: Text(context.tr(k)))]),
              ),
          ]),
        ),
        gap12,
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: SwitchListTile(
            value: false,
            onChanged: null,
            secondary: const Icon(Icons.volunteer_activism_outlined),
            title: Text(context.tr('data_donation')),
            subtitle: Text(context.tr('data_donation_sub')),
          ),
        ),
        gap16,
        OutlinedButton.icon(
          onPressed: () {
            final data = {
              'profiles': s.profiles.map((e) => e.toJson()).toList(),
              'readings': s.readings.map((e) => e.toJson()).toList(),
              'results': s.results.map((e) => e.toJson()).toList(),
              'medicines': s.medicines.map((e) => e.toJson()).toList(),
            };
            SharePlus.instance.share(ShareParams(text: const JsonEncoder.withIndent(' ').convert(data), subject: 'SmartHealth AI data export'));
          },
          icon: const Icon(Icons.ios_share_rounded),
          label: Text(context.tr('export_data')),
        ),
        gap12,
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.red, side: const BorderSide(color: AppColors.red)),
          onPressed: () async {
            if (await confirm(context, context.tr('delete_all'), context.tr('delete_all_body'), ok: context.tr('delete'))) {
              await s.deleteAll();
              if (context.mounted) Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const OnboardingScreen()), (_) => false);
            }
          },
          icon: const Icon(Icons.delete_forever_rounded),
          label: Text(context.tr('delete_all')),
        ),
        gap16,
        InfoBanner(text: context.tr('disclaimer'), icon: Icons.medical_information_outlined, color: AppColors.amber),
      ]),
    );
  }
}
