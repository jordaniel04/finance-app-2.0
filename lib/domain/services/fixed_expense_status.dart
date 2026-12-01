import 'dart:math' as math;

import '../entities/fixed_expense_entity.dart';
import '../entities/transaction_entity.dart';

/// Estado de un gasto fijo en un mes concreto. Se calcula en memoria: no se guarda.
enum FixedPaymentStatus { paid, pending, overdue }

/// Fila de "Compromisos del mes".
class FixedExpenseMonthItem {
  final FixedExpenseEntity expense;

  /// Mes que cubre, formato `yyyy-MM`.
  final String period;
  final FixedPaymentStatus status;
  final DateTime dueDate;

  /// Pago real de este mes, si existe.
  final TransactionEntity? payment;

  /// Monto de referencia: promedio de pagos anteriores (si hay 2 o más) o el monto aproximado.
  final double reference;

  /// Rango de pagos anteriores (solo si hay 2 o más).
  final double? usualMin;
  final double? usualMax;

  /// Pago de este mes mayor que el 120 % de la referencia (solo informativo).
  final bool higherThanUsual;

  const FixedExpenseMonthItem({
    required this.expense,
    required this.period,
    required this.status,
    required this.dueDate,
    required this.reference,
    this.payment,
    this.usualMin,
    this.usualMax,
    this.higherThanUsual = false,
  });

  bool get isPaid => status == FixedPaymentStatus.paid;
}

/// Mes en formato `yyyy-MM`.
String periodKey(int year, int month) =>
    '$year-${month.toString().padLeft(2, '0')}';

/// Día de vencimiento dentro del mes. Si el día no existe (p. ej. 31 en abril), usa el último.
DateTime dueDateOf(FixedExpenseEntity expense, int year, int month) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, math.min(expense.dayOfMonth, lastDay));
}

/// Si el gasto aplica en el mes [key] (`yyyy-MM`).
bool isActiveIn(FixedExpenseEntity expense, String key) {
  if (!expense.active) return false;
  if (expense.startMonth.compareTo(key) > 0) return false;
  final end = expense.endMonth;
  return end == null || end.compareTo(key) >= 0;
}

/// Pagos reales de [fixedId] anteriores a [key], del más reciente al más antiguo.
List<TransactionEntity> priorPayments(
  String fixedId,
  List<TransactionEntity> transactions,
  String key,
) {
  final list = transactions
      .where(
        (t) =>
            t.fixedExpenseId == fixedId &&
            t.period != null &&
            t.period!.compareTo(key) < 0,
      )
      .toList()
    ..sort((a, b) => b.period!.compareTo(a.period!));
  return list;
}

/// Referencia efectiva: promedio de los 3 pagos anteriores más recientes.
/// Con menos de 2 pagos anteriores, usa el monto aproximado declarado.
double referenceAmount(FixedExpenseEntity expense, List<TransactionEntity> priorDesc) {
  final recent = priorDesc.take(3).map((t) => t.amount).toList();
  if (recent.length < 2) return expense.expectedAmount;
  return recent.reduce((a, b) => a + b) / recent.length;
}

/// Compromisos de un mes: estado de cada gasto fijo activo en ese mes, ordenado por vencimiento.
///
/// [now] decide si un gasto impago ya está vencido (pasó su día de vencimiento).
List<FixedExpenseMonthItem> buildMonth({
  required List<FixedExpenseEntity> expenses,
  required List<TransactionEntity> transactions,
  required int year,
  required int month,
  required DateTime now,
}) {
  final key = periodKey(year, month);
  final items = <FixedExpenseMonthItem>[];

  for (final expense in expenses) {
    if (!isActiveIn(expense, key)) continue;

    TransactionEntity? payment;
    for (final t in transactions) {
      if (t.fixedExpenseId == expense.id && t.period == key) {
        payment = t;
        break;
      }
    }

    final prior = priorPayments(expense.id, transactions, key);
    final recent = prior.take(3).map((t) => t.amount).toList();
    final reference = referenceAmount(expense, prior);
    final due = dueDateOf(expense, year, month);
    final endOfDue = DateTime(due.year, due.month, due.day, 23, 59);

    final FixedPaymentStatus status;
    if (payment != null) {
      status = FixedPaymentStatus.paid;
    } else if (now.isAfter(endOfDue)) {
      status = FixedPaymentStatus.overdue;
    } else {
      status = FixedPaymentStatus.pending;
    }

    items.add(
      FixedExpenseMonthItem(
        expense: expense,
        period: key,
        status: status,
        dueDate: due,
        reference: reference,
        payment: payment,
        usualMin: recent.length >= 2 ? recent.reduce(math.min) : null,
        usualMax: recent.length >= 2 ? recent.reduce(math.max) : null,
        higherThanUsual: payment != null &&
            recent.length >= 2 &&
            payment.amount > reference * 1.2,
      ),
    );
  }

  items.sort((a, b) => a.dueDate.compareTo(b.dueDate));
  return items;
}

/// Suma de referencias de lo que falta pagar.
double totalPending(List<FixedExpenseMonthItem> items) => items
    .where((i) => !i.isPaid)
    .fold(0.0, (sum, i) => sum + i.reference);

/// Impagos que vencen dentro de [days] días desde [now] (incluye los ya vencidos).
List<FixedExpenseMonthItem> upcomingUnpaid(
  List<FixedExpenseMonthItem> items,
  DateTime now, {
  int days = 7,
}) {
  final limit = DateTime(now.year, now.month, now.day + days, 23, 59);
  return items
      .where((i) => !i.isPaid && !i.dueDate.isAfter(limit))
      .toList();
}
