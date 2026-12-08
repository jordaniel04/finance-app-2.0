import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/utils/app_theme.dart';
import '../../core/utils/icon_map.dart';
import '../../domain/entities/fixed_expense_entity.dart';
import '../blocs/fixed_expense_cubit.dart';
import '../blocs/fixed_expense_state.dart';
import '../blocs/transaction_cubit.dart';
import '../widgets/fixed_expense_dialog.dart';

/// Lista de gastos fijos (referencias). Se gestiona desde Configuración.
class FixedExpensesPage extends StatelessWidget {
  const FixedExpensesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final state = context.watch<FixedExpenseCubit>().state;
    context.watch<TransactionCubit>(); // reconstruye cuando cargan las categorías

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.surface,
        elevation: 0,
        title: Text(
          'Gastos fijos',
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.bold, fontSize: 20),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showFixedExpenseDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo'),
      ),
      body: switch (state) {
        FixedExpenseError(:final message) => Center(
            child: Text(message, style: TextStyle(color: c.textSecondary)),
          ),
        FixedExpenseLoaded(:final expenses) when expenses.isEmpty => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Aún no tienes gastos fijos.\nAgrega luz, agua, celular, internet o alquiler.',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textMuted, fontSize: 15),
              ),
            ),
          ),
        FixedExpenseLoaded(:final expenses) => ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: expenses.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) => _FixedExpenseTile(expense: expenses[i]),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _FixedExpenseTile extends StatelessWidget {
  final FixedExpenseEntity expense;
  const _FixedExpenseTile({required this.expense});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fmt = NumberFormat.currency(locale: 'en_US', symbol: 'S/.', decimalDigits: 2);
    final categories = context.read<TransactionCubit>().allCategories;
    final category = categories.where((cat) => cat.id == expense.categoryId).firstOrNull;
    final color = category != null ? Color(category.colorValue) : c.iconMuted;

    return InkWell(
      onTap: () => showFixedExpenseDialog(context, expense: expense),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.surfaceBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                category != null ? iconDataFromName(category.iconName) : Icons.label_outline,
                color: color,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    expense.name,
                    style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${category?.name ?? 'Sin categoría'} · vence el día ${expense.dayOfMonth}',
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'aprox. ${fmt.format(expense.expectedAmount)}',
                  style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w500, fontSize: 13),
                ),
                if (!expense.active)
                  Text('Inactivo', style: TextStyle(color: c.textMuted, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
