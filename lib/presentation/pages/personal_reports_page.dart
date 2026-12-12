import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/utils/app_theme.dart';
import '../../core/utils/icon_map.dart';
import '../../core/utils/personal_space_constants.dart';
import '../../domain/entities/category_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/entities/transaction_type.dart';
import '../../domain/services/month_summary.dart';
import '../blocs/auth_cubit.dart';
import '../blocs/savings_cubit.dart';
import '../blocs/theme_cubit.dart';
import '../blocs/transaction_cubit.dart';
import '../blocs/transaction_state.dart';
import '../widgets/add_transaction_dialog.dart';

class PersonalReportsPage extends StatefulWidget {
  final VoidCallback onSwitchWorkspace;

  const PersonalReportsPage({super.key, required this.onSwitchWorkspace});

  @override
  State<PersonalReportsPage> createState() => _PersonalReportsPageState();
}

class _PersonalReportsPageState extends State<PersonalReportsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String? _selectedDetailCategoryId;
  PersonalSpaceFilter _annualFilter = PersonalSpaceFilter.all;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final isDark = context.watch<ThemeCubit>().state;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.surface,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Reportes',
          style: TextStyle(
            color: c.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: [
          _ReportsMonthPickerButton(),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: c.textSecondary),
            color: c.surface,
            onSelected: (value) {
              if (value == 'switch') {
                widget.onSwitchWorkspace();
              } else if (value == 'theme') {
                context.read<ThemeCubit>().toggleTheme();
              } else if (value == 'logout') {
                context.read<AuthCubit>().signOut();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'switch',
                child: Row(
                  children: [
                    Icon(Icons.apps_rounded, color: c.textPrimary, size: 20),
                    const SizedBox(width: 12),
                    Text('Cambiar de espacio',
                        style: TextStyle(color: c.textPrimary)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'theme',
                child: Row(
                  children: [
                    Icon(
                      isDark
                          ? Icons.light_mode_rounded
                          : Icons.dark_mode_rounded,
                      color: c.textPrimary,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      isDark ? 'Tema claro' : 'Tema oscuro',
                      style: TextStyle(color: c.textPrimary),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded,
                        color: AppColors.danger, size: 20),
                    SizedBox(width: 12),
                    Text('Cerrar sesión',
                        style: TextStyle(color: AppColors.danger)),
                  ],
                ),
              ),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: c.primary,
          labelColor: c.textPrimary,
          unselectedLabelColor: c.iconMuted,
          labelStyle:
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          tabs: const [
            Tab(text: 'Mensual'),
            Tab(text: 'Anual'),
            Tab(text: 'Detalle'),
          ],
        ),
      ),
      body: BlocBuilder<TransactionCubit, TransactionState>(
        builder: (context, state) {
          if (state is TransactionLoading || state is TransactionInitial) {
            return Center(child: CircularProgressIndicator(color: c.primary));
          }
          if (state is TransactionError) {
            return Center(
              child: Text(state.message,
                  style: TextStyle(color: c.textSecondary)),
            );
          }
          if (state is! TransactionLoaded) return const SizedBox.shrink();

          final cubit = context.read<TransactionCubit>();
          final personalTxs = cubit.allTransactions
              .where((tx) =>
                  PersonalSpaceConstants.allCategoryIds.contains(tx.categoryId))
              .toList();
          final personalCategories = cubit.allCategories
              .where((cat) =>
                  PersonalSpaceConstants.allCategoryIds.contains(cat.id))
              .toList();

          return TabBarView(
            controller: _tabController,
            children: [
              _MensualTab(
                month: state.selectedMonth,
                year: state.selectedYear,
                transactions: personalTxs,
                onCategoryTap: (catId) {
                  setState(() => _selectedDetailCategoryId = catId);
                  _tabController.animateTo(2);
                },
              ),
              _AnualTab(
                year: state.selectedYear,
                transactions: personalTxs,
                filter: _annualFilter,
                onFilterChanged: (f) => setState(() => _annualFilter = f),
              ),
              _DetalleTab(
                month: state.selectedMonth,
                year: state.selectedYear,
                transactions: personalTxs,
                categories: personalCategories,
                selectedCategoryId: _selectedDetailCategoryId,
                onCategorySelected: (catId) =>
                    setState(() => _selectedDetailCategoryId = catId),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─── Tab 1: Mensual ─────────────────────────────────────────────────────────

class _MensualTab extends StatelessWidget {
  final int month;
  final int year;
  final List<TransactionEntity> transactions;
  final ValueChanged<String> onCategoryTap;

  const _MensualTab({
    required this.month,
    required this.year,
    required this.transactions,
    required this.onCategoryTap,
  });

  double _sumCategory(List<TransactionEntity> monthTxs, String categoryId) {
    double total = 0;
    for (final tx in monthTxs) {
      if (tx.categoryId == categoryId) total += tx.amount;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(
        locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

    final summary = summarizeMonth(
      transactions: transactions,
      month: month,
      year: year,
      now: DateTime.now(),
      includeAllFundingSources: true,
    );
    final monthTxs = summary.monthTransactions;
    final netMonth = summary.incomes - summary.expenses;
    final marginPct =
        summary.incomes > 0 ? (netMonth / summary.incomes) * 100 : null;

    // Agendas
    final agendasIn =
        _sumCategory(monthTxs, PersonalSpaceConstants.agendasIncomeId);
    final agendasOut =
        _sumCategory(monthTxs, PersonalSpaceConstants.agendasExpenseId);
    final agendasNet = agendasIn - agendasOut;

    // Terapias
    final terapiasIn =
        _sumCategory(monthTxs, PersonalSpaceConstants.terapiasIncomeId);
    final terapiasUtiles =
        _sumCategory(monthTxs, PersonalSpaceConstants.terapiasExpenseId);
    final consultorioRent =
        _sumCategory(monthTxs, PersonalSpaceConstants.consultorioRentExpenseId);
    final terapiasOut = terapiasUtiles + consultorioRent;
    final terapiasNet = terapiasIn - terapiasOut;

    final monthName = DateFormat.MMMM('es_PE').format(DateTime(year, month));
    final capMonth = monthName.isEmpty
        ? monthName
        : monthName[0].toUpperCase() + monthName.substring(1);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Tarjeta: Resultado solo del mes
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Resultado de $capMonth $year',
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _MetricTile(
                      label: 'Ingresos del mes',
                      value: '+${fmt.format(summary.incomes)}',
                      color: AppColors.income,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricTile(
                      label: 'Egresos del mes',
                      value: '-${fmt.format(summary.expenses)}',
                      color: AppColors.expense,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: (netMonth >= 0 ? AppColors.income : AppColors.expense)
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        (netMonth >= 0 ? AppColors.income : AppColors.expense)
                            .withValues(alpha: 0.28),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            netMonth >= 0
                                ? 'Ganancia del mes'
                                : 'Déficit del mes',
                            style: TextStyle(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            marginPct != null
                                ? (netMonth >= 0
                                    ? 'Te quedó el ${marginPct.toStringAsFixed(0)}% de tus ingresos'
                                    : 'Gastaste más de lo que ingresó')
                                : 'Ingresos menos egresos de $capMonth',
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${netMonth >= 0 ? "+" : "-"}${fmt.format(netMonth.abs())}',
                      style: TextStyle(
                        color: netMonth >= 0
                            ? AppColors.income
                            : AppColors.expense,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Tarjeta separada: Caja Chica (cómo se llega al saldo acumulado)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.account_balance_wallet_outlined,
                      color: c.primary, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Caja Chica · Saldo acumulado',
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _LedgerRow(
                label: 'Saldo de meses anteriores',
                value:
                    '${summary.previousBalance >= 0 ? "+" : "-"}${fmt.format(summary.previousBalance.abs())}',
                valueColor: summary.previousBalance >= 0
                    ? AppColors.income
                    : AppColors.expense,
              ),
              const SizedBox(height: 8),
              _LedgerRow(
                label: 'Resultado de $capMonth',
                value:
                    '${netMonth >= 0 ? "+" : "-"}${fmt.format(netMonth.abs())}',
                valueColor:
                    netMonth >= 0 ? AppColors.income : AppColors.expense,
              ),
              const SizedBox(height: 10),
              Divider(color: c.divider, height: 1),
              const SizedBox(height: 10),
              _LedgerRow(
                label: 'Saldo actual en caja',
                value:
                    '${summary.totalBalance >= 0 ? "" : "-"}${fmt.format(summary.totalBalance.abs())}',
                valueColor: summary.totalBalance >= 0
                    ? c.textPrimary
                    : AppColors.expense,
                isTotal: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'POR ACTIVIDAD',
          style: TextStyle(
            color: c.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),

        // Tarjeta Agendas
        _ActivityBreakdownCard(
          title: 'Agendas',
          icon: Icons.book_rounded,
          accentColor: const Color(0xFF2E7D32),
          netAmount: agendasNet,
          incomes: agendasIn,
          rows: [
            _BreakdownLine(
              label: 'Ingresos · Agendas',
              amount: agendasIn,
              isIncome: true,
              onTap: () =>
                  onCategoryTap(PersonalSpaceConstants.agendasIncomeId),
            ),
            _BreakdownLine(
              label: 'Egresos · Útiles Agenda',
              amount: agendasOut,
              isIncome: false,
              onTap: () =>
                  onCategoryTap(PersonalSpaceConstants.agendasExpenseId),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Tarjeta Terapias
        _ActivityBreakdownCard(
          title: 'Terapias',
          icon: Icons.psychology_rounded,
          accentColor: const Color(0xFF7B1FA2),
          netAmount: terapiasNet,
          incomes: terapiasIn,
          rows: [
            _BreakdownLine(
              label: 'Ingresos · Terapias',
              amount: terapiasIn,
              isIncome: true,
              onTap: () =>
                  onCategoryTap(PersonalSpaceConstants.terapiasIncomeId),
            ),
            _BreakdownLine(
              label: 'Egresos · Útiles de Terapias',
              amount: terapiasUtiles,
              isIncome: false,
              onTap: () =>
                  onCategoryTap(PersonalSpaceConstants.terapiasExpenseId),
            ),
            _BreakdownLine(
              label: 'Egresos · Alquiler Consultorio',
              amount: consultorioRent,
              isIncome: false,
              onTap: () =>
                  onCategoryTap(PersonalSpaceConstants.consultorioRentExpenseId),
            ),
          ],
        ),
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final bool isTotal;

  const _LedgerRow({
    required this.label,
    required this.value,
    required this.valueColor,
    this.isTotal = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isTotal ? c.textPrimary : c.textSecondary,
            fontSize: isTotal ? 14 : 13,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: isTotal ? 16 : 13,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: c.textMuted, fontSize: 11)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _BreakdownLine {
  final String label;
  final double amount;
  final bool isIncome;
  final VoidCallback onTap;

  const _BreakdownLine({
    required this.label,
    required this.amount,
    required this.isIncome,
    required this.onTap,
  });
}

class _ActivityBreakdownCard extends StatefulWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final double netAmount;
  final double incomes;
  final List<_BreakdownLine> rows;

  const _ActivityBreakdownCard({
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.netAmount,
    required this.incomes,
    required this.rows,
  });

  @override
  State<_ActivityBreakdownCard> createState() => _ActivityBreakdownCardState();
}

class _ActivityBreakdownCardState extends State<_ActivityBreakdownCard> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(
        locale: 'en_US', symbol: 'S/.', decimalDigits: 2);
    final margin =
        widget.incomes > 0 ? (widget.netAmount / widget.incomes) * 100 : null;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.surfaceBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: widget.accentColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(widget.icon,
                        color: widget.accentColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${widget.netAmount >= 0 ? "+" : "-"}${fmt.format(widget.netAmount.abs())}',
                        style: TextStyle(
                          color: widget.netAmount >= 0
                              ? AppColors.income
                              : AppColors.expense,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      if (margin != null && widget.netAmount > 0)
                        Text(
                          'Te quedó el ${margin.toStringAsFixed(0)}%',
                          style: TextStyle(color: c.textMuted, fontSize: 11),
                        ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: c.textMuted,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          if (_isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                children: [
                  Divider(color: c.divider, height: 1),
                  const SizedBox(height: 6),
                  ...widget.rows.map(
                    (r) => InkWell(
                      onTap: r.onTap,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.label,
                                style: TextStyle(
                                    color: c.textSecondary, fontSize: 13),
                              ),
                            ),
                            Text(
                              '${r.isIncome ? "+" : "-"}${fmt.format(r.amount)}',
                              style: TextStyle(
                                color: r.isIncome
                                    ? AppColors.income
                                    : AppColors.expense,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right,
                                color: c.textMuted, size: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Tab 2: Anual ───────────────────────────────────────────────────────────

class _AnualTab extends StatelessWidget {
  final int year;
  final List<TransactionEntity> transactions;
  final PersonalSpaceFilter filter;
  final ValueChanged<PersonalSpaceFilter> onFilterChanged;

  const _AnualTab({
    required this.year,
    required this.transactions,
    required this.filter,
    required this.onFilterChanged,
  });

  static const _monthLabels = [
    'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
    'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
  ];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(
        locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

    final allowedIds = filter.categoryIds;
    final incomesByMonth = List.filled(12, 0.0);
    final expensesByMonth = List.filled(12, 0.0);

    for (final tx in transactions) {
      if (tx.date.year != year) continue;
      if (!allowedIds.contains(tx.categoryId)) continue;
      final idx = tx.date.month - 1;
      if (tx.type == TransactionType.income) {
        incomesByMonth[idx] += tx.amount;
      } else {
        expensesByMonth[idx] += tx.amount;
      }
    }

    final totalIn = incomesByMonth.fold(0.0, (a, b) => a + b);
    final totalOut = expensesByMonth.fold(0.0, (a, b) => a + b);
    final totalNet = totalIn - totalOut;
    final maxVal = [
      ...incomesByMonth,
      ...expensesByMonth,
    ].fold(0.0, math.max);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Chips de filtro
        Row(
          children: PersonalSpaceFilter.values.map((f) {
            final selected = f == filter;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(f.label),
                selected: selected,
                onSelected: (_) => onFilterChanged(f),
                selectedColor: c.primary,
                backgroundColor: c.monthChipUnselected,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : c.textSecondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  fontSize: 13,
                ),
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                showCheckmark: false,
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),

        // Resumen anual
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Acumulado $year · ${filter.label}',
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${totalNet >= 0 ? "+" : "-"}${fmt.format(totalNet.abs())}',
                style: TextStyle(
                  color: totalNet >= 0 ? AppColors.income : AppColors.expense,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricTile(
                      label: 'Ingresos $year',
                      value: '+${fmt.format(totalIn)}',
                      color: AppColors.income,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricTile(
                      label: 'Egresos $year',
                      value: '-${fmt.format(totalOut)}',
                      color: AppColors.expense,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Gráfico de barras mensual
        Container(
          padding: const EdgeInsets.fromLTRB(12, 18, 16, 12),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 16),
                child: Text(
                  'Ingresos vs Egresos ($year)',
                  style: TextStyle(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              SizedBox(
                height: 210,
                child: maxVal == 0
                    ? Center(
                        child: Text(
                          'Sin movimientos registrados en $year',
                          style: TextStyle(color: c.textMuted, fontSize: 13),
                        ),
                      )
                    : BarChart(
                        BarChartData(
                          maxY: maxVal * 1.15,
                          barTouchData: BarTouchData(enabled: true),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            getDrawingHorizontalLine: (_) => FlLine(
                              color: c.divider,
                              strokeWidth: 1,
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 44,
                                getTitlesWidget: (val, _) => Text(
                                  val >= 1000
                                      ? '${(val / 1000).toStringAsFixed(1)}k'
                                      : val.toStringAsFixed(0),
                                  style: TextStyle(
                                      color: c.textMuted, fontSize: 10),
                                ),
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (val, _) {
                                  final i = val.toInt();
                                  if (i < 0 || i >= 12) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      _monthLabels[i],
                                      style: TextStyle(
                                          color: c.textMuted, fontSize: 10),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          barGroups: List.generate(12, (i) {
                            return BarChartGroupData(
                              x: i,
                              barsSpace: 2,
                              barRods: [
                                BarChartRodData(
                                  toY: incomesByMonth[i],
                                  color: AppColors.income,
                                  width: 6,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                ),
                                BarChartRodData(
                                  toY: expensesByMonth[i],
                                  color: AppColors.expense,
                                  width: 6,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                ),
                              ],
                            );
                          }),
                        ),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Lista de meses con actividad
        ...List.generate(12, (i) => i)
            .where((i) => incomesByMonth[i] > 0 || expensesByMonth[i] > 0)
            .toList()
            .reversed
            .map((i) {
          final inc = incomesByMonth[i];
          final exp = expensesByMonth[i];
          final net = inc - exp;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.surfaceBorder),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Text(
                    _monthLabels[i],
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '+${fmt.format(inc)}',
                        style: const TextStyle(
                          color: AppColors.income,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '-${fmt.format(exp)}',
                        style: const TextStyle(
                          color: AppColors.expense,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${net >= 0 ? "+" : "-"}${fmt.format(net.abs())}',
                  style: TextStyle(
                    color: net >= 0 ? AppColors.income : AppColors.expense,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

// ─── Tab 3: Detalle ─────────────────────────────────────────────────────────

class _DetalleTab extends StatelessWidget {
  final int month;
  final int year;
  final List<TransactionEntity> transactions;
  final List<CategoryEntity> categories;
  final String? selectedCategoryId;
  final ValueChanged<String?> onCategorySelected;

  const _DetalleTab({
    required this.month,
    required this.year,
    required this.transactions,
    required this.categories,
    required this.selectedCategoryId,
    required this.onCategorySelected,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(
        locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

    final filtered = transactions
        .where(
          (tx) =>
              tx.date.month == month &&
              tx.date.year == year &&
              (selectedCategoryId == null ||
                  tx.categoryId == selectedCategoryId),
        )
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    double total = 0;
    for (final tx in filtered) {
      total += tx.type == TransactionType.income ? tx.amount : -tx.amount;
    }

    return Column(
      children: [
        // Selector de categoría
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('Todas'),
                  selected: selectedCategoryId == null,
                  onSelected: (_) => onCategorySelected(null),
                  selectedColor: c.primary,
                  backgroundColor: c.monthChipUnselected,
                  labelStyle: TextStyle(
                    color: selectedCategoryId == null
                        ? Colors.white
                        : c.textSecondary,
                    fontSize: 12,
                  ),
                  side: BorderSide.none,
                  showCheckmark: false,
                ),
              ),
              ...categories.map((cat) {
                final isSelected = selectedCategoryId == cat.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(cat.name),
                    selected: isSelected,
                    onSelected: (_) => onCategorySelected(cat.id),
                    selectedColor: c.primary,
                    backgroundColor: c.monthChipUnselected,
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : c.textSecondary,
                      fontSize: 12,
                    ),
                    side: BorderSide.none,
                    showCheckmark: false,
                  ),
                );
              }),
            ],
          ),
        ),
        if (filtered.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${filtered.length} movimiento${filtered.length == 1 ? "" : "s"}',
                  style: TextStyle(color: c.textMuted, fontSize: 12),
                ),
                Text(
                  'Total: ${total >= 0 ? "+" : "-"}${fmt.format(total.abs())}',
                  style: TextStyle(
                    color: total >= 0 ? AppColors.income : AppColors.expense,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'Sin movimientos para esta selección.',
                    style: TextStyle(color: c.textMuted, fontSize: 14),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final tx = filtered[index];
                    final isIncome = tx.type == TransactionType.income;
                    CategoryEntity? cat;
                    for (final item in categories) {
                      if (item.id == tx.categoryId) {
                        cat = item;
                        break;
                      }
                    }
                    final catColor =
                        cat != null ? Color(cat.colorValue) : Colors.grey;
                    final catIcon = cat != null
                        ? iconDataFromName(cat.iconName)
                        : Icons.label_outline;

                    return InkWell(
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (_) => MultiBlocProvider(
                            providers: [
                              BlocProvider.value(
                                  value: context.read<TransactionCubit>()),
                              BlocProvider.value(
                                  value: context.read<AuthCubit>()),
                              BlocProvider.value(
                                  value: context.read<SavingsCubit>()),
                            ],
                            child: AddTransactionDialog(
                              transaction: tx,
                              allowedCategoryIds:
                                  PersonalSpaceConstants.allCategoryIds,
                              allowMoveToSavings: false,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.surfaceBorder),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: catColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(catIcon, color: catColor, size: 18),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cat?.name ?? 'Sin categoría',
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    '${DateFormat('d MMM yyyy', 'es_PE').format(tx.date)}${tx.description.isNotEmpty ? ' · ${tx.description}' : ''}',
                                    style: TextStyle(
                                      color: c.textMuted,
                                      fontSize: 12,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${isIncome ? "+" : "-"}${fmt.format(tx.amount)}',
                              style: TextStyle(
                                color: isIncome
                                    ? AppColors.income
                                    : AppColors.expense,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ─── Month Picker Button (sincronizado con TransactionCubit) ────────────────

class _ReportsMonthPickerButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return BlocBuilder<TransactionCubit, TransactionState>(
      builder: (context, state) {
        if (state is! TransactionLoaded) return const SizedBox.shrink();
        return InkWell(
          onTap: () => _showMonthPicker(context, state),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            margin: const EdgeInsets.only(right: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: c.divider,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Mes',
                        style: TextStyle(color: c.iconMuted, fontSize: 10)),
                    Text(
                      '${state.selectedMonth}/${state.selectedYear}',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 6),
                Icon(Icons.calendar_month_rounded,
                    color: c.textSecondary, size: 20),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showMonthPicker(BuildContext context, TransactionLoaded state) {
    final c = AppColors.of(context);
    int tempMonth = state.selectedMonth;
    int tempYear = state.selectedYear;
    const months = [
      'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
      'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
    ];

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: c.surface,
          title: Text('Seleccionar Mes',
              style: TextStyle(color: c.textPrimary)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: Icon(Icons.chevron_left, color: c.textPrimary),
                    onPressed: () => setS(() => tempYear--),
                  ),
                  Text('$tempYear',
                      style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: Icon(Icons.chevron_right, color: c.textPrimary),
                    onPressed: () => setS(() => tempYear++),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(12, (i) {
                  final m = i + 1;
                  final isSelected = m == tempMonth;
                  return GestureDetector(
                    onTap: () => setS(() => tempMonth = m),
                    child: Container(
                      width: 70,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? c.primary
                            : c.monthChipUnselected,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        months[i].substring(0, 3),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isSelected ? Colors.white : c.iconMuted,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Cancelar', style: TextStyle(color: c.iconMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: c.primary),
              onPressed: () {
                context
                    .read<TransactionCubit>()
                    .changeFilter(tempMonth, tempYear);
                Navigator.pop(dialogContext);
              },
              child: const Text('Aplicar',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
