import 'package:flutter/material.dart';
import '../theme/klaro.dart';
import 'budgets_screen.dart';
import 'home_screen.dart';
import 'recurring_screen.dart';
import 'settings_screen.dart';
import 'trends_screen.dart';

/// The signed-in app: a bottom navigation bar over the five main areas.
///
/// Trends, Budgets and Upcoming payments used to be reachable only through
/// small app-bar icons and the ⋮ overflow menu, so most people would never
/// have found them. A bottom bar makes every main feature one tap away and
/// visible from the first launch.
///
/// Tabs are built lazily — the first time they are opened — and then kept
/// alive in an [IndexedStack], so switching back keeps scroll position and
/// doesn't refetch (Upcoming payments calls the API when it is created).
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  static const budgetsTab = 2;

  /// Switch tabs from inside a tab (e.g. Home's budget bar → Budgets). Returns
  /// false when there is no shell above [context], so callers can fall back to
  /// pushing the screen.
  static bool showTab(BuildContext context, int index) {
    final shell = context.findAncestorStateOfType<_MainShellState>();
    if (shell == null) return false;
    shell._select(index);
    return true;
  }

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  final Set<int> _visited = {0};

  static const _tabs = <_Tab>[
    _Tab('Home', Icons.home_outlined, Icons.home_rounded),
    _Tab('Trends', Icons.insights_outlined, Icons.insights_rounded),
    _Tab('Budgets', Icons.account_balance_wallet_outlined,
        Icons.account_balance_wallet_rounded),
    _Tab('Upcoming', Icons.event_repeat_outlined, Icons.event_repeat_rounded),
    _Tab('Settings', Icons.settings_outlined, Icons.settings_rounded),
  ];

  Widget _build(int i) => switch (i) {
        0 => const HomeScreen(),
        1 => const TrendsScreen(),
        2 => const BudgetsScreen(),
        3 => const RecurringScreen(),
        _ => const SettingsScreen(),
      };

  void _select(int i) {
    if (i == _index) return;
    setState(() {
      _index = i;
      _visited.add(i);
    });
  }

  @override
  Widget build(BuildContext context) {
    // System back on another tab returns to Home instead of closing the app —
    // what people expect from a bottom-bar app.
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            for (var i = 0; i < _tabs.length; i++)
              _visited.contains(i) ? _build(i) : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Klaro.line)),
          ),
          child: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _select,
            destinations: [
              for (final t in _tabs)
                NavigationDestination(
                  icon: Icon(t.icon),
                  selectedIcon: Icon(t.selectedIcon),
                  label: t.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
