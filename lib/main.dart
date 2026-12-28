import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/ai/tree_model.dart';
import 'core/data/app_state.dart';
import 'core/l10n/l10n.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'features/help/step_help.dart';
import 'features/intro/intro_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/app_shell.dart';
import 'widgets/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  StepFlow.openHelp = showStepHelp;
  runApp(const BootApp());
}

/// Shows the hospital-style opening while the data and the 10 AI models load, then the app.
class BootApp extends StatefulWidget {
  const BootApp({super.key});
  @override
  State<BootApp> createState() => _BootAppState();
}

class _BootAppState extends State<BootApp> {
  AppState? _state;
  final _loaded = ValueNotifier<bool>(false);
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = await AppState.create();
    if (mounted) setState(() => _state = state);
    try {
      await ModelRegistry.instance.loadAll();
    } catch (_) {}
    _loaded.value = true;
    // reminders are set up in the background; the app never waits for them
    NotificationService.instance.init();
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    final Widget child;
    if (_done && s != null) {
      child = ChangeNotifierProvider.value(key: const ValueKey('app'), value: s, child: const SmartHealthApp());
    } else {
      final lang = s?.localeCode ?? 'ur';
      child = MaterialApp(
        key: const ValueKey('intro'),
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(lang),
        // until the settings are read (a few ms) show the same teal as the native splash
        home: s == null
            ? const Scaffold(backgroundColor: AppColors.teal)
            : IntroScreen(
                // first launch = full intro; afterwards the short version
                full: !s.flag('introSeen'),
                loaded: _loaded,
                tagline: L10n.tr(lang, 'intro_tagline'),
                loadingText: L10n.tr(lang, 'intro_loading'),
                onDone: () {
                  s.setFlag('introSeen', true);
                  setState(() => _done = true);
                },
              ),
      );
    }
    return AnimatedSwitcher(duration: const Duration(milliseconds: 450), child: child);
  }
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
