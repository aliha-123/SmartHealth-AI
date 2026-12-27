import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/ai/tree_model.dart';
import 'core/data/app_state.dart';
import 'core/l10n/l10n.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  final state = await AppState.create();
  await ModelRegistry.instance.loadAll();
  await NotificationService.instance.init();
  runApp(ChangeNotifierProvider.value(value: state, child: const SmartHealthApp()));
}

class SmartHealthApp extends StatelessWidget {
  const SmartHealthApp({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final lang = s.localeCode;
    return MaterialApp(
      title: 'SmartHealth AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(lang),
      darkTheme: AppTheme.dark(lang),
      themeMode: s.themeMode,
      locale: L10n.localeOf(lang),
      supportedLocales: L10n.supportedLocales,
      localizationsDelegates: L10n.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(s.textScale)),
        child: child!,
      ),
      home: s.onboarded && s.activeProfile != null ? const AppShell() : const OnboardingScreen(),
    );
  }
}
