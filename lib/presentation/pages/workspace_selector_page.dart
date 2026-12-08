import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/utils/app_theme.dart';
import '../blocs/auth_cubit.dart';
import '../blocs/auth_state.dart';
import '../blocs/theme_cubit.dart';
import 'main_shell.dart';
import 'personal_space_shell.dart';

enum _WorkspaceMode { selector, personal, general }

/// Contenedor para la usuaria con acceso a "Leidy Personal".
/// Permite alternar entre el selector inicial, "Leidy Personal" y "Finanzas Generales"
/// sin apilar rutas en el Navigator.
class WorkspaceHost extends StatefulWidget {
  const WorkspaceHost({super.key});

  @override
  State<WorkspaceHost> createState() => _WorkspaceHostState();
}

class _WorkspaceHostState extends State<WorkspaceHost> {
  _WorkspaceMode _mode = _WorkspaceMode.selector;

  void _openSelector() => setState(() => _mode = _WorkspaceMode.selector);
  void _openPersonal() => setState(() => _mode = _WorkspaceMode.personal);
  void _openGeneral() => setState(() => _mode = _WorkspaceMode.general);

  @override
  Widget build(BuildContext context) {
    switch (_mode) {
      case _WorkspaceMode.selector:
        return WorkspaceSelectorPage(
          onSelectPersonal: _openPersonal,
          onSelectGeneral: _openGeneral,
        );
      case _WorkspaceMode.personal:
        return PersonalSpaceShell(onSwitchWorkspace: _openSelector);
      case _WorkspaceMode.general:
        return MainShell(onSwitchWorkspace: _openSelector);
    }
  }
}

/// Pantalla de bienvenida con dos tarjetas grandes para elegir el espacio de trabajo.
class WorkspaceSelectorPage extends StatelessWidget {
  final VoidCallback onSelectPersonal;
  final VoidCallback onSelectGeneral;

  const WorkspaceSelectorPage({
    super.key,
    required this.onSelectPersonal,
    required this.onSelectGeneral,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final isDark = context.watch<ThemeCubit>().state;
    final authState = context.watch<AuthCubit>().state;
    final firstName = _extractFirstName(authState);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: isDark ? 'Cambiar a tema claro' : 'Cambiar a tema oscuro',
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              color: c.iconMuted,
            ),
            onPressed: () => context.read<ThemeCubit>().toggleTheme(),
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: Icon(Icons.logout_rounded, color: c.iconMuted),
            onPressed: () => context.read<AuthCubit>().signOut(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    firstName != null ? 'Hola, $firstName' : '¡Bienvenida!',
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '¿A dónde deseas ingresar hoy?',
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 28),
                  _WorkspaceCard(
                    title: 'Leidy Personal',
                    subtitle: 'Agendas, Terapias, Alquiler del consultorio y reportes de tu caja chica.',
                    badge: 'Mi espacio',
                    icon: Icons.auto_stories_rounded,
                    accentColor: const Color(0xFF00897B),
                    onTap: onSelectPersonal,
                  ),
                  const SizedBox(height: 16),
                  _WorkspaceCard(
                    title: 'Finanzas Generales',
                    subtitle: 'Todos los movimientos del hogar, reportes generales, préstamos y configuración.',
                    badge: 'Compartido',
                    icon: Icons.account_balance_wallet_rounded,
                    accentColor: c.primary,
                    onTap: onSelectGeneral,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _extractFirstName(AuthState state) {
    if (state is! Authenticated) return null;
    final name = state.user.displayName?.trim();
    if (name == null || name.isEmpty) return null;
    return name.split(RegExp(r'\s+')).first;
  }
}

class _WorkspaceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String badge;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;

  const _WorkspaceCard({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: accentColor, size: 30),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          color: accentColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      title,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: accentColor,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
