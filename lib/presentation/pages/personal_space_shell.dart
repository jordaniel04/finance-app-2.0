import 'package:flutter/material.dart';
import '../../core/utils/app_theme.dart';
import 'personal_dashboard_page.dart';
import 'personal_reports_page.dart';

/// Contenedor con navegación inferior de 2 tabs para el espacio "Leidy Personal":
/// Movimientos (caja chica) y Reportes.
class PersonalSpaceShell extends StatefulWidget {
  final VoidCallback onSwitchWorkspace;

  const PersonalSpaceShell({super.key, required this.onSwitchWorkspace});

  @override
  State<PersonalSpaceShell> createState() => _PersonalSpaceShellState();
}

class _PersonalSpaceShellState extends State<PersonalSpaceShell> {
  int _currentIndex = 0;

  late final List<Widget> _pages = [
    PersonalDashboardPage(onSwitchWorkspace: widget.onSwitchWorkspace),
    PersonalReportsPage(onSwitchWorkspace: widget.onSwitchWorkspace),
  ];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) => setState(() => _currentIndex = index),
        backgroundColor: c.surface,
        indicatorColor: c.primaryMuted,
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined, color: c.iconMuted),
            selectedIcon: Icon(Icons.receipt_long_rounded, color: c.primary),
            label: 'Movimientos',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined, color: c.iconMuted),
            selectedIcon: Icon(Icons.bar_chart_rounded, color: c.primary),
            label: 'Reportes',
          ),
        ],
      ),
    );
  }
}
