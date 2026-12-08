/// Parte de un pago que corresponde a capital (vuelve a Ahorros) e interés
/// (se registra como ingreso del mes).
class PaymentSplit {
  final double principal;
  final double interest;

  const PaymentSplit({required this.principal, required this.interest});
}

/// Reparte cada pago de un préstamo entre capital e interés.
///
/// Regla: el capital se cubre primero, en el orden de los pagos. Lo que
/// excede el capital pendiente es interés. Así, si el interés llega al final
/// (como suele pasar), los pagos anteriores son todos capital.
List<PaymentSplit> allocatePayments({
  required double originalAmount,
  required List<double> paymentAmounts,
}) {
  var remainingPrincipal = originalAmount < 0 ? 0.0 : originalAmount;
  final result = <PaymentSplit>[];

  for (final amount in paymentAmounts) {
    final principal = amount < remainingPrincipal ? amount : remainingPrincipal;
    remainingPrincipal -= principal;
    result.add(PaymentSplit(
      principal: _round2(principal),
      interest: _round2(amount - principal),
    ));
  }
  return result;
}

double _round2(double value) => (value * 100).roundToDouble() / 100;
