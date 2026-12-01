import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/utils/app_theme.dart';
import '../../domain/entities/fixed_expense_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/services/fixed_expense_status.dart';
import '../blocs/fixed_expense_cubit.dart';
import '../blocs/fixed_expense_state.dart';
import '../blocs/transaction_cubit.dart';
import '../widgets/pay_fixed_expense_dialog.dart';
import 'fixed_expenses_page.dart';

final _money = NumberFormat.currency(locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

/// Gastos fijos del mes: qué ya se pagó, qué falta y qué está vencido.
/// Navega solo dentro del año actual, que siempre está cargado en memoria.
class MonthlyCommitmentsPage extends StatefulWidget {
  const MonthlyCommitmentsPage({super.key});

  @override
  State<MonthlyCommitmentsPage> createState() => _MonthlyCommitmentsPageState();
}

class _MonthlyCommitmentsPageState extends State<MonthlyCommitmentsPage> {
  final _now = DateTime.now();
  late int _month = _now.month;

  void _goTo(int month) => setState(() => _month = month);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fixedState = context.watch<FixedExpenseCubit>().state;
    // Reconstruye cuando cambian las transacciones (pagos nuevos o borrados).
    context.watch<TransactionCubit>();
    final transactions = context.read<TransactionCubit>().allTransactions;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.surface,
        elevation: 0,
        title: Text(
          'Compromisos del mes',
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.bold, fontSize: 20),
        ),
        actions: [
          IconButton(
            tooltip: 'Gestionar gastos fijos',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FixedExpensesPage()),
            ),
          ),
        ],
      ),
      body: switch (fixedState) {
        FixedExpenseLoaded(:final expenses) => _buildBody(
            context,
            expenses: expenses,
            transactions: transactions,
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
  }) {
    final c = AppColors.of(context);
    final items = buildMonth(
      expenses: expenses,
      transactions: transactions,
      year: _now.year,
      month: _month,
      now: _now,
    );
    final paid = items.where((i) => i.isPaid).length;
    final overdue = items.where((i) => i.status == FixedPaymentStatus.overdue).length;
    final pending = totalPending(items);
    final monthLabel = DateFormat('MMMM yyyy', 'es_PE').format(DateTime(_now.year, _month));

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
                _capitalize(monthLabel),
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
        _SummaryCard(
          pending: pending,
          paid: paid,
          total: items.length,
          overdue: overdue,
        ),
        const SizedBox(height: 16),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              'No hay gastos fijos activos en este mes.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textMuted, fontSize: 15),
            ),
          )
        else
          for (final item in items) ...[
            _CommitmentTile(item: item),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  static String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

class _SummaryCard extends StatelessWidget {
  final double pending;
  final int paid;
  final int total;
  final int overdue;

  const _SummaryCard({
    required this.pending,
    required this.paid,
    required this.total,
    required this.overdue,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Te falta pagar', style: TextStyle(color: c.textMuted, fontSize: 13)),
          const SizedBox(height: 4),
          Text(
            _money.format(pending),
            style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.bold, fontSize: 24),
          ),
          const SizedBox(height: 8),
          Text(
            total == 0
                ? 'Sin gastos fijos este mes'
                : 'Pagados $paid de $total'
                    '${overdue > 0 ? ' · $overdue vencido${overdue > 1 ? 's' : ''}' : ''}',
            style: TextStyle(
              color: overdue > 0 ? AppColors.danger : c.textSecondary,
              fontSize: 13,
              fontWeight: overdue > 0 ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Monto de referencia: lo que falta sumando el promedio de tus pagos o el monto aproximado.',
            style: TextStyle(color: c.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _CommitmentTile extends StatelessWidget {
  final FixedExpenseMonthItem item;
  const _CommitmentTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final dueText = DateFormat('d MMM', 'es_PE').format(item.dueDate);

    final (label, color) = switch (item.status) {
      FixedPaymentStatus.paid => ('Pagado', AppColors.income),
      FixedPaymentStatus.overdue => ('Vencido', AppColors.danger),
      FixedPaymentStatus.pending => ('Pendiente', c.textMuted),
    };

    final String detail;
    if (item.isPaid) {
      detail = 'Pagaste ${_money.format(item.payment!.amount)}';
    } else {
      detail = 'Aprox. ${_money.format(item.reference)}';
    }
    final range = item.usualMin != null
        ? 'Rango usual S/ ${item.usualMin!.toStringAsFixed(0)}–${item.usualMax!.toStringAsFixed(0)}'
        : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.surfaceBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.expense.name,
                  style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text('Vence $dueText · $detail',
                    style: TextStyle(color: c.textSecondary, fontSize: 13)),
                if (range != null)
                  Text(range, style: TextStyle(color: c.textMuted, fontSize: 12)),
                if (item.higherThanUsual)
                  const Text(
                    'Más alto de lo usual',
                    style: TextStyle(color: Colors.orange, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
          if (!item.isPaid)
            TextButton(
              onPressed: () => showPayFixedExpenseDialog(context, item),
              child: const Text('Pagar'),
            ),
        ],
      ),
    );
  }
}
