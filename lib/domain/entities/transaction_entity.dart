import 'package:equatable/equatable.dart';
import 'transaction_type.dart';

/// Categoría de los retiros de Ahorros que se gastan sin categoría específica.
const kSavingsWithdrawalCategoryId = 'exp_retiro_ahorro';

/// Categoría de pago de estado de cuenta de tarjeta de crédito.
const kCardSettlementCategoryId = 'exp_tarjeta';

/// Categoría de seguro de desgravamen / cargos e intereses de tarjeta.
const kDesgravamenCategoryId = 'exp_desgravamen';

class TransactionEntity extends Equatable {
  final String id;
  final double amount;
  final String description;
  final DateTime date;
  final String categoryId;
  final TransactionType type;
  final String userId;
  final DateTime? createdAt;
  final String? createdBy;
  final DateTime? updatedAt;
  final String? updatedBy;
  final String? loanId;
  final String? savingsMovementId;

  /// Gasto fijo al que pertenece este pago (null si es un gasto normal).
  final String? fixedExpenseId;

  /// Mes que cubre el pago de un gasto fijo, formato `yyyy-MM`.
  final String? period;

  /// Tarjeta de crédito usada en una compra o liquidada en un pago de estado.
  final String? creditCardId;

  /// ID de la compra en `credit_card_purchases` (solo presente en compras con tarjeta).
  final String? cardPurchaseId;

  /// Cantidad de cuotas de la compra con tarjeta (informativo para UI).
  final int? installmentsCount;

  /// Período `yyyy-MM` liquidado cuando esta transacción es un pago de estado de cuenta.
  final String? cardSettlementPeriod;

  const TransactionEntity({
    required this.id,
    required this.amount,
    required this.description,
    required this.date,
    required this.categoryId,
    required this.type,
    required this.userId,
    this.createdAt,
    this.createdBy,
    this.updatedAt,
    this.updatedBy,
    this.loanId,
    this.savingsMovementId,
    this.fixedExpenseId,
    this.period,
    this.creditCardId,
    this.cardPurchaseId,
    this.installmentsCount,
    this.cardSettlementPeriod,
  });

  /// Gasto que sale de Ahorros (no resta del saldo general del banco).
  /// Mantiene compatibilidad con retiros antiguos que solo tenían `exp_retiro_ahorro`.
  bool get isFundedFromSavings =>
      savingsMovementId != null || categoryId == kSavingsWithdrawalCategoryId;

  /// Compra pagada con tarjeta de crédito (no resta del banco el día de compra).
  bool get isCreditCardPurchase => cardPurchaseId != null;

  /// Pago de estado de cuenta de tarjeta (resta del banco, no suma a reportes de categoría).
  bool get isCardSettlement => cardSettlementPeriod != null;

  /// True si el movimiento entra o sale directamente del saldo bancario/efectivo del hogar.
  bool get affectsCashBalance => !isFundedFromSavings && !isCreditCardPurchase;

  /// True si debe contabilizarse en gráficos y totales de consumo por categoría.
  bool get countsInCategoryReports => !isCardSettlement;

  @override
  List<Object?> get props => [
    id,
    amount,
    description,
    date,
    categoryId,
    type,
    userId,
    createdAt,
    createdBy,
    updatedAt,
    updatedBy,
    loanId,
    savingsMovementId,
    fixedExpenseId,
    period,
    creditCardId,
    cardPurchaseId,
    installmentsCount,
    cardSettlementPeriod,
  ];
}
