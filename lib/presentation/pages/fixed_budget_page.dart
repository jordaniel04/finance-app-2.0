import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/utils/app_theme.dart';
import '../../domain/entities/fixed_expense_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/services/fixed_budget_analysis.dart';
import '../../domain/services/fixed_expense_status.dart';
import '../blocs/fixed_expense_cubit.dart';
import '../blocs/fixed_expense_state.dart';
import '../blocs/transaction_cubit.dart';
import '../widgets/fixed_budget_card.dart';

/// Análisis de gastos fijos frente al ingreso, por mes del año actual.
class FixedBudgetPage extends StatefulWidget {
  const FixedBudgetPage({super.key});

  @override
  State<FixedBudgetPage> createState() => _FixedBudgetPageState();
}

class _FixedBudgetPageState extends State<FixedBudgetPage> {
  final _now = DateTime.now();
  late int _month = _now.month;

  void _goTo(int month) => setState(() => _month = month);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fixedState = context.watch<FixedExpenseCubit>().state;
    // Reconstruye cuando cambian las transacciones (ingresos o pagos nuevos).
    context.watch<TransactionCubit>();
    final transactions = context.read<TransactionCubit>().allTransactions;
    final monthLabel = DateFormat('MMMM yyyy', 'es_PE').format(DateTime(_now.year, _month));

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.surface,
        elevation: 0,
        title: Text(
          'Análisis de fijos',
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.bold, fontSize: 20),
        ),
      ),
      body: switch (fixedState) {
        FixedExpenseLoaded(:final expenses) => _buildBody(
            context,
            expenses: expenses,
            transactions: transactions,
            monthLabel: monthLabel,
          ),
        FixedExpenseError(:final message) =>
          Center(child: Text(message, style: TextStyle(color: c.textSecondary))),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required List<FixedExpenseEntity> expenses,
    required List<TransactionEntity> transactions,
    required String monthLabel,
  }) {
    final c = AppColors.of(context);
    final items = buildMonth(
      expenses: expenses,
      transactions: transactions,
      year: _now.year,
      month: _month,
      now: _now,
    );
    final analysis = analyzeFixedBudget(
      items: items,
      transactions: transactions,
      year: _now.year,
      month: _month,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: _month > 1 ? () => _goTo(_month - 1) : null,
            ),
            Expanded(
              child: Text(
                monthLabel.isEmpty ? '' : monthLabel[0].toUpperCase() + monthLabel.substring(1),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600, fontSize: 16),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: _month < 12 ? () => _goTo(_month + 1) : null,
            ),
          ],
        ),
        const SizedBox(height: 8),
        FixedBudgetCard(analysis: analysis),
      ],
    );
  }
}
