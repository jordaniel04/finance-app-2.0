import 'package:equatable/equatable.dart';

/// Suma [delta] meses a un período `yyyy-MM`.
String shiftPeriod(String yyyyMm, int delta) {
  final parts = yyyyMm.split('-');
  final year = int.parse(parts[0]);
  final month = int.parse(parts[1]);
  final shifted = DateTime(year, month + delta, 1);
  return '${shifted.year}-${shifted.month.toString().padLeft(2, '0')}';
}

double _round2(double value) => (value * 100).roundToDouble() / 100;

/// Detalle de una cuota específica perteneciente a un período `yyyy-MM`.
class InstallmentSlice extends Equatable {
  final int index; // 1..total
  final int total;
  final String period;
  final double principal;
  final double interest;
  final bool isPaid;

  const InstallmentSlice({
    required this.index,
    required this.total,
    required this.period,
    required this.principal,
    required this.interest,
    required this.isPaid,
  });

  double get amount => _round2(principal + interest);

  @override
  List<Object?> get props => [index, total, period, principal, interest, isPaid];
}

/// Compra realizada con tarjeta de crédito (en 1 cuota o en N cuotas).
///
/// Al crearla se genera también una `TransactionEntity` vinculada en su categoría
/// real (`transactions/{id}_tx`) por [totalAmount]. El pago mensual del estado
/// de cuenta liquida las cuotas de cada período sin duplicar el gasto en reportes.
class CreditCardPurchaseEntity extends Equatable {
  final String id;
  final String cardId;
  final String description;
  final String categoryId;

  /// Monto real de la compra (el que entra en la categoría de reportes).
  final double totalAmount;

  /// Monto que cobra la tarjeta por cada cuota (puede incluir interés).
  final double installmentAmount;

  /// Cantidad total de cuotas (1 = pago directo al siguiente cierre).
  final int installmentsCount;

  /// Primer período `yyyy-MM` en que se paga la cuota 1.
  final String firstBillingMonth;

  /// Períodos `yyyy-MM` ya pagados en un estado de cuenta.
  final List<String> paidPeriods;

  final DateTime purchaseDate;
  final String? fixedExpenseId;
  final String? fixedExpensePeriod;
  final String userId;
  final String? createdBy;
  final DateTime? createdAt;

  const CreditCardPurchaseEntity({
    required this.id,
    required this.cardId,
    required this.description,
    required this.categoryId,
    required this.totalAmount,
    required this.installmentAmount,
    required this.installmentsCount,
    required this.firstBillingMonth,
    this.paidPeriods = const [],
    required this.purchaseDate,
    this.fixedExpenseId,
    this.fixedExpensePeriod,
    required this.userId,
    this.createdBy,
    this.createdAt,
  });

  /// Todas las cuotas generadas por esta compra, ordenadas del período 1 al N.
  List<InstallmentSlice> get schedule {
    final n = installmentsCount < 1 ? 1 : installmentsCount;
    final totalInstallmentsSum = _round2(installmentAmount * n);
    final hasInterest = totalInstallmentsSum > totalAmount + 0.01;
    final basePrincipal = hasInterest
        ? _round2(totalAmount / n)
        : _round2(installmentAmount);

    final paidSet = paidPeriods.toSet();
    final result = <InstallmentSlice>[];
    double accumulatedPrincipal = 0;

    for (var i = 0; i < n; i++) {
      final period = shiftPeriod(firstBillingMonth, i);
      final isLast = i == n - 1;
      final principal = isLast
          ? _round2((totalAmount - accumulatedPrincipal).clamp(0, double.infinity))
          : basePrincipal;
      accumulatedPrincipal = _round2(accumulatedPrincipal + principal);

      final interest = hasInterest
          ? _round2((installmentAmount - principal).clamp(0, double.infinity))
          : 0.0;

      result.add(
        InstallmentSlice(
          index: i + 1,
          total: n,
          period: period,
          principal: principal,
          interest: interest,
          isPaid: paidSet.contains(period),
        ),
      );
    }
    return result;
  }

  /// Devuelve la cuota correspondiente a [period] (`yyyy-MM`), o `null` si esta
  /// compra no tiene cuota en ese período.
  InstallmentSlice? sliceForPeriod(String period) {
    for (final s in schedule) {
      if (s.period == period) return s;
    }
    return null;
  }

  bool get isFullyPaid => schedule.every((s) => s.isPaid);

  bool get hasAnyPaidInstallment => paidPeriods.isNotEmpty;

  int get remainingInstallments => schedule.where((s) => !s.isPaid).length;

  /// Deuda total pendiente (suma de todas las cuotas aún no pagadas).
  double get remainingDebt => _round2(
    schedule.where((s) => !s.isPaid).fold(0.0, (sum, s) => sum + s.amount),
  );

  CreditCardPurchaseEntity copyWith({
    List<String>? paidPeriods,
  }) {
    return CreditCardPurchaseEntity(
      id: id,
      cardId: cardId,
      description: description,
      categoryId: categoryId,
      totalAmount: totalAmount,
      installmentAmount: installmentAmount,
      installmentsCount: installmentsCount,
      firstBillingMonth: firstBillingMonth,
      paidPeriods: paidPeriods ?? this.paidPeriods,
      purchaseDate: purchaseDate,
      fixedExpenseId: fixedExpenseId,
      fixedExpensePeriod: fixedExpensePeriod,
      userId: userId,
      createdBy: createdBy,
      createdAt: createdAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    cardId,
    description,
    categoryId,
    totalAmount,
    installmentAmount,
    installmentsCount,
    firstBillingMonth,
    paidPeriods,
    purchaseDate,
    fixedExpenseId,
    fixedExpensePeriod,
    userId,
    createdBy,
    createdAt,
  ];
}
