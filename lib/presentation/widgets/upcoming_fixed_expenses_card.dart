import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../core/utils/app_theme.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/services/credit_card_statement.dart';
import '../../domain/services/fixed_expense_status.dart';
import '../blocs/credit_card_cubit.dart';
import '../blocs/credit_card_state.dart';
import '../blocs/fixed_expense_cubit.dart';
import '../blocs/fixed_expense_state.dart';
import '../pages/credit_cards_page.dart';
import '../pages/monthly_commitments_page.dart';

/// Resumen compacto de pagos fijos impagos que vencen en los próximos 7 días
/// o ya vencieron. Ocupa una sola línea; al tocarla abre "Compromisos del mes".
/// No se muestra si no hay nada pendiente.
class UpcomingFixedExpensesCard extends StatelessWidget {
  final List<TransactionEntity> transactions;

  const UpcomingFixedExpensesCard({super.key, required this.transactions});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BlocBuilder<FixedExpenseCubit, FixedExpenseState>(
          builder: (context, state) {
            if (state is! FixedExpenseLoaded) return const SizedBox.shrink();
            final items = upcomingUnpaid(
              buildMonth(
                expenses: state.expenses,
                transactions: transactions,
                year: now.year,
                month: now.month,
                now: now,
              ),
              now,
            );
            if (items.isEmpty) return const SizedBox.shrink();
            return _Bar(items: items, now: now);
          },
        ),
        BlocBuilder<CreditCardCubit, CreditCardState>(
          builder: (context, ccState) {
            if (ccState is! CreditCardLoaded) return const SizedBox.shrink();
            final dues = upcomingCardDues(
              cards: ccState.cards,
              purchases: ccState.purchases,
              now: now,
            );
            if (dues.isEmpty) return const SizedBox.shrink();
            return _CardDueBar(due: dues.first, count: dues.length, now: now);
          },
        ),
      ],
    );
  }
}

class _CardDueBar extends StatelessWidget {
  final UpcomingCardDue due;
  final int count;
  final DateTime now;

  const _CardDueBar({
    required this.due,
    required this.count,
    required this.now,
  });

  bool _isToday(DateTime d) =>
      d.year == now.year && d.month == now.month && d.day == now.day;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final money =
        NumberFormat.currency(locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

    final String label;
    final Color labelColor;
    if (due.isOverdue) {
      label = 'Tarjeta ${due.card.name} · Pago vencido (${due.period})';
      labelColor = AppColors.danger;
    } else if (_isToday(due.dueDate)) {
      label = 'Tarjeta ${due.card.name} · Vence hoy';
      labelColor = c.textPrimary;
    } else {
      final dateStr = DateFormat('d MMM', 'es_PE').format(due.dueDate);
      label = count > 1
          ? 'Tarjetas ($count) · ${due.card.name} vence $dateStr'
          : 'Tarjeta ${due.card.name} · Vence $dateStr';
      labelColor = c.textPrimary;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: due.isOverdue
            ? AppColors.danger.withValues(alpha: 0.12)
            : c.primaryMuted,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CreditCardsPage(
                initialCardId: due.card.id,
                initialPeriod: due.period,
              ),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: due.isOverdue
                    ? AppColors.danger
                    : c.primary.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.credit_card_rounded, color: c.primary, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: labelColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  money.format(due.pendingAmount),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                Icon(Icons.chevron_right, color: c.textMuted, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  final List<FixedExpenseMonthItem> items;
  final DateTime now;
  const _Bar({required this.items, required this.now});

  bool _isToday(DateTime d) => d.year == now.year && d.month == now.month && d.day == now.day;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final money = NumberFormat.currency(locale: 'en_US', symbol: 'S/.', decimalDigits: 2);

    // Vencido = el día ya terminó sin pago (lo calcula buildMonth). Hoy todavía no vence.
    final overdue = items.where((i) => i.status == FixedPaymentStatus.overdue).toList();
    final dueToday = items.where((i) => i.status != FixedPaymentStatus.overdue && _isToday(i.dueDate)).toList();
    final total = items.fold(0.0, (s, i) => s + i.reference);
    final next = items.first;

    final String label;
    final Color labelColor;
    if (overdue.isNotEmpty) {
      final n = overdue.length;
      label = 'Pagos fijos · $n vencido${n > 1 ? 's' : ''}';
      labelColor = AppColors.danger;
    } else if (dueToday.isNotEmpty) {
      label = 'Pagos fijos · Vence hoy: ${dueToday.first.expense.name}';
      labelColor = c.textPrimary;
    } else {
      label = 'Pagos fijos · Próximo: ${next.expense.name} ${DateFormat('d MMM', 'es_PE').format(next.dueDate)}';
      labelColor = c.textPrimary;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: overdue.isNotEmpty
            ? AppColors.danger.withValues(alpha: 0.12)
            : c.primaryMuted,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MonthlyCommitmentsPage()),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: overdue.isNotEmpty
                    ? AppColors.danger
                    : c.primary.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.event_repeat_rounded, color: c.primary, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: labelColor, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  money.format(total),
                  style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                ),
                Icon(Icons.chevron_right, color: c.textMuted, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
