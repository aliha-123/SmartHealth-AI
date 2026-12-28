import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../care/care_screen.dart';
import '../emergency/sos_screen.dart';
import '../home/home_screen.dart';
import '../home/simple_home.dart';
import '../more/more_screen.dart';
import '../more/settings_screen.dart';
import '../screening/screening_hub.dart';
import '../trends/trends_screen.dart';

/// Responsive navigation: bottom bar on phones, side rail on tablets, extended rail on desktop.
/// The red SOS button is always one tap away (H1).
class AppShell extends StatefulWidget {
  const AppShell({super.key});
  static void go(BuildContext context, int tab) => context.findAncestorStateOfType<_AppShellState>()?._set(tab);
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  void _set(int t) => setState(() => _tab = t);

  static const _icons = [
    (Icons.home_outlined, Icons.home_rounded, 'nav_home'),
    (Icons.health_and_safety_outlined, Icons.health_and_safety_rounded, 'nav_check'),
    (Icons.insights_outlined, Icons.insights_rounded, 'nav_trends'),
    (Icons.spa_outlined, Icons.spa_rounded, 'nav_care'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'nav_more'),
  ];

  @override
  Widget build(BuildContext context) => ShakeSosListener(
        onTrigger: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SosScreen(autoSms: true))),
        child: _build(context),
      );

  Widget _build(BuildContext context) {
    if (context.watch<AppState>().simpleMode) return const SimpleHome();
    final pages = const [HomeScreen(), ScreeningHub(), TrendsScreen(), CareScreen(), MoreScreen()];
    final body = IndexedStack(index: _tab, children: pages);
    final sos = FloatingActionButton.extended(
      heroTag: 'sos',
      backgroundColor: AppColors.red,
      foregroundColor: Colors.white,
      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SosScreen())),
      icon: const Icon(Icons.sos_rounded),
      label: Text(context.tr('sos')),
    );
    if (context.isTablet) {
      return Scaffold(
        floatingActionButton: sos,
        body: SafeArea(
          child: Row(children: [
            NavigationRail(
              extended: context.isWide,
              minExtendedWidth: 220,
              selectedIndex: _tab,
              onDestinationSelected: _set,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: context.isWide
                    ? Row(mainAxisSize: MainAxisSize.min, children: [
                        const _Logo(size: 40),
                        gap12,
                        Text('SmartHealth AI', style: context.tt.titleMedium?.copyWith(fontFamily: 'Poppins')),
                      ])
                    : const _Logo(size: 40),
              ),
              destinations: [
                for (final i in _icons)
                  NavigationRailDestination(icon: Icon(i.$1), selectedIcon: Icon(i.$2), label: Text(context.tr(i.$3))),
              ],
            ),
            VerticalDivider(width: 1, color: context.cs.outline),
            Expanded(child: body),
          ]),
        ),
      );
    }
    return Scaffold(
      body: body,
      floatingActionButton: sos,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _set,
        destinations: [
          for (final i in _icons) NavigationDestination(icon: Icon(i.$1), selectedIcon: Icon(i.$2), label: context.tr(i.$3)),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({this.size = 36});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [AppColors.teal, AppColors.navy], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(Icons.monitor_heart_rounded, color: Colors.white, size: size * 0.58),
      );
}

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 36});
  final double size;
  @override
  Widget build(BuildContext context) => _Logo(size: size);
}
