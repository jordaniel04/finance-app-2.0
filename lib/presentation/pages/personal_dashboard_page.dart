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
import '../blocs/auth_state.dart';
import '../blocs/savings_cubit.dart';
import '../blocs/theme_cubit.dart';
import '../blocs/transaction_cubit.dart';
import '../blocs/transaction_state.dart';
import '../widgets/add_transaction_dialog.dart';

class PersonalDashboardPage extends StatefulWidget {
  final VoidCallback onSwitchWorkspace;

  const PersonalDashboardPage({super.key, required this.onSwitchWorkspace});

  @override
  State<PersonalDashboardPage> createState() => _PersonalDashboardPageState();
}

class _PersonalDashboardPageState extends State<PersonalDashboardPage> {
  PersonalSpaceFilter _filter = PersonalSpaceFilter.all;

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
          'Leidy Personal',
          style: TextStyle(
            color: c.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: [
          _PersonalMonthPickerButton(),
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
          final allowedIds = _filter.categoryIds;
          final filteredAll = cubit.allTransactions
              .where((tx) => allowedIds.contains(tx.categoryId))
              .toList();

          final summary = summarizeMonth(
            transactions: filteredAll,
            month: state.selectedMonth,
            year: state.selectedYear,
            now: DateTime.now(),
            includeAllFundingSources: true,
          );

          final monthTransactions = [...summary.monthTransactions]
            ..sort((a, b) => b.date.compareTo(a.date));

          return Stack(
            children: [
              Column(
                children: [
                  _FilterChipBar(
                    selected: _filter,
                    onSelected: (f) => setState(() => _filter = f),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () {
                        final authState =
                            context.read<AuthCubit>().state as Authenticated;
                        return cubit.loadTransactions(
                          authState.user.id,
                          month: state.selectedMonth,
                          year: state.selectedYear,
                        );
                      },
                      child: _buildDayGroupList(
                        context,
                        monthTransactions,
                        state.categories,
                      ),
                    ),
                  ),
                  _PersonalBottomSummaryBar(summary: summary),
                ],
              ),
              Positioned(
                right: 0,
                bottom: 60,
                child: _EdgeFab(
                  onPressed: () => _showAddTransactionDialog(context),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDayGroupList(
    BuildContext context,
    List<TransactionEntity> transactions,
    List<CategoryEntity> categories,
  ) {
    final c = AppColors.of(context);
    if (transactions.isEmpty) {
      return ListView(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_stories_rounded,
                    color: c.textDisabled, size: 60),
                const SizedBox(height: 16),
                Text(
                  'No hay movimientos de ${_filter == PersonalSpaceFilter.all ? "Agendas ni Terapias" : _filter.label} en este mes.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textMuted, fontSize: 15),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final Map<String, List<TransactionEntity>> grouped = {};
    for (final tx in transactions) {
      final key = DateFormat('yyyy-MM-dd').format(tx.date);
      grouped.putIfAbsent(key, () => []);
      grouped[key]!.add(tx);
    }
    final dayKeys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 80),
      itemCount: dayKeys.length,
      itemBuilder: (context, index) {
        final dayTransactions = grouped[dayKeys[index]]!;
        return _PersonalDayGroup(
          date: dayTransactions.first.date,
          transactions: dayTransactions,
          categories: categories,
          isInitiallyExpanded: index == 0,
          onTapTransaction: (tx) => _showAddTransactionDialog(context, tx: tx),
        );
      },
    );
  }

  void _showAddTransactionDialog(BuildContext context,
      {TransactionEntity? tx}) {
    showDialog(
      context: context,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: context.read<TransactionCubit>()),
          BlocProvider.value(value: context.read<AuthCubit>()),
          BlocProvider.value(value: context.read<SavingsCubit>()),
        ],
        child: AddTransactionDialog(
          transaction: tx,
          allowedCategoryIds: PersonalSpaceConstants.allCategoryIds,
          allowMoveToSavings: false,
        ),
      ),
    );
  }
}

// ─── Filter Chip Bar ────────────────────────────────────────────────────────

class _FilterChipBar extends StatelessWidget {
  final PersonalSpaceFilter selected;
  final ValueChanged<PersonalSpaceFilter> onSelected;

  const _FilterChipBar({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.divider)),
      ),
      child: Row(
        children: PersonalSpaceFilter.values.map((filter) {
          final isSelected = filter == selected;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(filter.label),
              selected: isSelected,
              onSelected: (_) => onSelected(filter),
              selectedColor: c.primary,
              backgroundColor: c.monthChipUnselected,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : c.textSecondary,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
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
    );
  }
}

// ─── Month Picker Button ────────────────────────────────────────────────────

class _PersonalMonthPickerButton extends StatelessWidget {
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

// ─── Day Group ──────────────────────────────────────────────────────────────

class _PersonalDayGroup extends StatefulWidget {
  final DateTime date;
  final List<TransactionEntity> transactions;
  final List<CategoryEntity> categories;
  final bool isInitiallyExpanded;
  final ValueChanged<TransactionEntity> onTapTransaction;

  const _PersonalDayGroup({
    required this.date,
    required this.transactions,
    required this.categories,
    required this.onTapTransaction,
    this.isInitiallyExpanded = false,
  });

  @override
  State<_PersonalDayGroup> createState() => _PersonalDayGroupState();
}

class _PersonalDayGroupState extends State<_PersonalDayGroup> {
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.isInitiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(
        locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

    double dayIncomes = 0;
    double dayExpenses = 0;
    for (final tx in widget.transactions) {
      if (tx.type == TransactionType.income) {
        dayIncomes += tx.amount;
      } else {
        dayExpenses += tx.amount;
      }
    }

    final dayName = _cap(DateFormat.EEEE('es_PE').format(widget.date));
    final monthName = _cap(DateFormat.MMMM('es_PE').format(widget.date));
    final dateLabel =
        '$dayName, ${widget.date.day} $monthName ${widget.date.year}';

    return Column(
      children: [
        InkWell(
          onTap: () => setState(() => _isExpanded = !_isExpanded),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(bottom: BorderSide(color: c.divider)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    dateLabel,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (dayIncomes > 0) ...[
                  Text(
                    '+${fmt.format(dayIncomes)}',
                    style: const TextStyle(
                      color: AppColors.income,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (dayExpenses > 0)
                  Text(
                    '-${fmt.format(dayExpenses)}',
                    style: const TextStyle(
                      color: AppColors.expense,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                const SizedBox(width: 12),
                Icon(
                  _isExpanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: c.textMuted,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
        if (_isExpanded)
          Container(
            color: c.background,
            child: Column(
              children: widget.transactions
                  .map(
                    (tx) => _PersonalTransactionRow(
                      transaction: tx,
                      categories: widget.categories,
                      onTap: () => widget.onTapTransaction(tx),
                    ),
                  )
                  .toList(),
            ),
          ),
      ],
    );
  }

  String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

class _PersonalTransactionRow extends StatelessWidget {
  final TransactionEntity transaction;
  final List<CategoryEntity> categories;
  final VoidCallback onTap;

  const _PersonalTransactionRow({
    required this.transaction,
    required this.categories,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(
        locale: 'en_US', symbol: 'S/.', decimalDigits: 2);
    final isIncome = transaction.type == TransactionType.income;
    final timeStr = DateFormat.Hm().format(transaction.date);

    CategoryEntity? category;
    for (final cat in categories) {
      if (cat.id == transaction.categoryId) {
        category = cat;
        break;
      }
    }

    final categoryName = category?.name ?? 'Sin categoría';
    final categoryColor =
        category != null ? Color(category.colorValue) : Colors.grey;
    final categoryIcon = category != null
        ? iconDataFromName(category.iconName)
        : Icons.label_outline;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.divider)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 48,
              child: Text(
                timeStr,
                style: TextStyle(
                  color: c.iconMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: categoryColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(categoryIcon, color: categoryColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          categoryName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (transaction.isFundedFromSavings) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: c.primaryMuted,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Ahorros',
                            style: TextStyle(
                              color: c.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      if (transaction.isCreditCardPurchase) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: c.primaryMuted,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            (transaction.installmentsCount ?? 1) > 1
                                ? 'Tarjeta · ${transaction.installmentsCount} cuotas'
                                : 'Tarjeta',
                            style: TextStyle(
                              color: c.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (transaction.description.isNotEmpty)
                    Text(
                      transaction.description,
                      style: TextStyle(color: c.textMuted, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Text(
              '${isIncome ? "+" : "-"}${fmt.format(transaction.amount)}',
              style: TextStyle(
                color: isIncome ? AppColors.income : AppColors.expense,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Bottom Summary Bar ─────────────────────────────────────────────────────

class _PersonalBottomSummaryBar extends StatelessWidget {
  final MonthSummary summary;

  const _PersonalBottomSummaryBar({required this.summary});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(
        locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.summaryBar,
        border: Border(top: BorderSide(color: c.primary, width: 1.5)),
      ),
      child: Row(
        children: [
          _SummaryItem(
            label: 'Saldo Anterior',
            value: fmt.format(summary.previousBalance),
            color: summary.previousBalance >= 0
                ? AppColors.income
                : AppColors.expense,
          ),
          _VerticalDivider(),
          _SummaryItem(
            label: 'Ingresos',
            value: '+${fmt.format(summary.incomes)}',
            color: AppColors.income,
          ),
          _VerticalDivider(),
          _SummaryItem(
            label: 'Egresos',
            value: '-${fmt.format(summary.expenses)}',
            color: AppColors.expense,
          ),
          _VerticalDivider(),
          _SummaryItem(
            label: 'Saldo Total',
            value: fmt.format(summary.totalBalance),
            color: summary.totalBalance >= 0
                ? c.textPrimary
                : AppColors.expense,
            isBold: true,
          ),
        ],
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool isBold;

  const _SummaryItem({
    required this.label,
    required this.value,
    required this.color,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(color: c.iconMuted, fontSize: 10),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              fontSize: isBold ? 13 : 11,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: c.divider,
    );
  }
}

// ─── Edge FAB ───────────────────────────────────────────────────────────────

class _EdgeFab extends StatelessWidget {
  final VoidCallback onPressed;

  const _EdgeFab({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return GestureDetector(
      onTap: onPressed,
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(32),
          bottomLeft: Radius.circular(24),
          topRight: Radius.circular(6),
          bottomRight: Radius.circular(6),
        ),
        child: Container(
          width: 56,
          height: 72,
          decoration: BoxDecoration(
            color: c.primary,
            boxShadow: [
              BoxShadow(
                color: c.primary.withValues(alpha: 0.35),
                blurRadius: 6,
                offset: const Offset(-2, 2),
              ),
            ],
          ),
          child: const Center(
            child: Icon(Icons.add, color: Colors.white, size: 28),
          ),
        ),
      ),
    );
  }
}
