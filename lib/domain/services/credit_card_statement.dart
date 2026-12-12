import '../entities/credit_card_entity.dart';
import '../entities/credit_card_purchase_entity.dart';

double _round2(double value) => (value * 100).roundToDouble() / 100;

/// Línea individual dentro del estado de cuenta de un mes.
class StatementLine {
  final CreditCardPurchaseEntity purchase;
  final InstallmentSlice slice;

  const StatementLine({required this.purchase, required this.slice});
}

/// Resumen del estado de cuenta de una tarjeta para un período `yyyy-MM`.
class CardStatementSummary {
  final CreditCardEntity card;
  final String period;
  final DateTime dueDate;

  /// Todas las líneas (cuotas) que corresponden a [period].
  final List<StatementLine> lines;

  /// Total del período aún pendiente de pago.
  final double pendingAmount;

  /// Total del período ya pagado.
  final double paidAmount;

  /// Suma de cuotas impagas de períodos posteriores a [period].
  final double futureDebt;

  /// Suma de cuotas impagas de períodos anteriores a [period] (atrasadas).
  final double overduePriorDebt;

  const CardStatementSummary({
    required this.card,
    required this.period,
    required this.dueDate,
    required this.lines,
    required this.pendingAmount,
    required this.paidAmount,
    required this.futureDebt,
    required this.overduePriorDebt,
  });

  double get totalForPeriod => _round2(pendingAmount + paidAmount);

  double get totalCardDebt => _round2(overduePriorDebt + pendingAmount + futureDebt);

  List<StatementLine> get unpaidLines =>
      lines.where((l) => !l.slice.isPaid).toList();

  bool get isFullyPaid => lines.isNotEmpty && unpaidLines.isEmpty;
}

/// Calcula el estado de cuenta de [card] para [period] (`yyyy-MM`).
CardStatementSummary buildCardStatement({
  required CreditCardEntity card,
  required List<CreditCardPurchaseEntity> purchases,
  required String period,
}) {
  final lines = <StatementLine>[];
  double pending = 0;
  double paid = 0;
  double future = 0;
  double overduePrior = 0;

  for (final purchase in purchases) {
    if (purchase.cardId != card.id) continue;
    for (final slice in purchase.schedule) {
      final cmp = slice.period.compareTo(period);
      if (cmp == 0) {
        lines.add(StatementLine(purchase: purchase, slice: slice));
        if (slice.isPaid) {
          paid += slice.amount;
        } else {
          pending += slice.amount;
        }
      } else if (cmp > 0 && !slice.isPaid) {
        future += slice.amount;
      } else if (cmp < 0 && !slice.isPaid) {
        overduePrior += slice.amount;
      }
    }
  }

  lines.sort((a, b) => a.purchase.purchaseDate.compareTo(b.purchase.purchaseDate));

  return CardStatementSummary(
    card: card,
    period: period,
    dueDate: card.dueDateForPeriod(period),
    lines: lines,
    pendingAmount: _round2(pending),
    paidAmount: _round2(paid),
    futureDebt: _round2(future),
    overduePriorDebt: _round2(overduePrior),
  );
}

/// Aviso de estado de cuenta próximo a vencer o vencido para mostrar en Dashboard.
class UpcomingCardDue {
  final CreditCardEntity card;
  final String period;
  final DateTime dueDate;
  final double pendingAmount;
  final bool isOverdue;

  const UpcomingCardDue({
    required this.card,
    required this.period,
    required this.dueDate,
    required this.pendingAmount,
    required this.isOverdue,
  });
}

/// Devuelve tarjetas activas con saldo impago que vence en los próximos [days]
/// días o ya venció (revisa mes actual y mes anterior por si quedó algo atrasado).
List<UpcomingCardDue> upcomingCardDues({
  required List<CreditCardEntity> cards,
  required List<CreditCardPurchaseEntity> purchases,
  required DateTime now,
  int days = 7,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final horizon = today.add(Duration(days: days));
  final currentPeriod = '${now.year}-${now.month.toString().padLeft(2, '0')}';
  final prevPeriod = shiftPeriod(currentPeriod, -1);
  final nextPeriod = shiftPeriod(currentPeriod, 1);

  final results = <UpcomingCardDue>[];

  for (final card in cards.where((c) => c.active)) {
    for (final period in [prevPeriod, currentPeriod, nextPeriod]) {
      final stmt = buildCardStatement(
        card: card,
        purchases: purchases,
        period: period,
      );
      if (stmt.pendingAmount <= 0) continue;

      final dueDayStart = DateTime(stmt.dueDate.year, stmt.dueDate.month, stmt.dueDate.day);
      final isOverdue = dueDayStart.isBefore(today);
      final withinHorizon = !dueDayStart.isAfter(horizon);

      if (isOverdue || withinHorizon) {
        results.add(
          UpcomingCardDue(
            card: card,
            period: period,
            dueDate: stmt.dueDate,
            pendingAmount: stmt.pendingAmount,
            isOverdue: isOverdue,
          ),
        );
      }
    }
  }

  results.sort((a, b) => a.dueDate.compareTo(b.dueDate));
  return results;
}
